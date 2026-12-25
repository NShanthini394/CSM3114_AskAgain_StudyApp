import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../data/notebook.dart';
import 'generation.dart';
import 'generation_background.dart';
import 'generation_cancellation.dart';
import 'generation_input.dart';
import 'generation_quota.dart';
import 'source_notes.dart';

/// One visible question-generation job for this running app.
///
/// Finished batches are also checkpointed by [Generation], so retrying can
/// continue from the first unfinished batch after a transient failure.
class GenerationJob extends ChangeNotifier {
  GenerationJob._();

  static final instance = GenerationJob._();

  // --- Public Observable State ---

  bool visible = false;
  bool running = false;
  String stage = '';
  String? resultId;
  String? error;
  int completedBatches = 0;
  int totalBatches = 0;
  bool cancelling = false;
  DateTime? retryAfter;

  // --- Private Job State ---

  Timer? _retryTimer;
  GenerationCancellation? _cancellation;
  Notebook? _book;
  Notes? _notes;
  Map<int, String>? _pages;
  int? _count;
  StudyRecord? _settings;

  // --- Getters ---

  /// Fractional completion in `[0.0, 1.0]`, or `null` while batch count is
  /// unknown.
  double? get progress => totalBatches == 0
      ? null
      : (completedBatches / totalBatches).clamp(0.0, 1.0);

  /// Whether a provider quota cooldown is currently blocking retries.
  bool get coolingDown => retryAfter?.isAfter(DateTime.now()) ?? false;

  // --- Job Lifecycle ---

  /// Starts a new question-generation job if none is currently running.
  /// Returns `false` if a job is already active.
  bool start(
    Notebook book,
    Notes notes,
    Map<int, String> pages,
    int count,
    StudyRecord settings,
  ) {
    if (running) return false;

    _retryTimer?.cancel();
    retryAfter = null;
    _book = book;
    _notes = notes;
    _pages = Map.of(pages);
    _count = count;
    _settings = Map.of(settings);

    visible = true;
    running = true;
    cancelling = false;
    _cancellation = GenerationCancellation();
    resultId = null;
    error = null;
    stage = 'Preparing your notes…';
    completedBatches = 0;
    totalBatches = 0;
    notifyListeners();

    unawaited(_run());
    return true;
  }

  /// Retries the last failed job once any active cooldown has elapsed.
  void retry() {
    if (coolingDown) return;
    if (running ||
        _book == null ||
        _notes == null ||
        _pages == null ||
        _count == null ||
        _settings == null) {
      return;
    }
    start(_book!, _notes!, _pages!, _count!, _settings!);
  }

  /// Hides the completed or paused job banner and clears retained inputs.
  void dismiss() {
    if (running) return;
    _clearSessionReferences();
    visible = false;
    notifyListeners();
  }

  /// Cancels an active generation job, or discards a paused/failed job's
  /// checkpoint when not running.
  void cancel() {
    if (!running) {
      if (error == null) return;
      _clearPausedCheckpoint();
      _clearSessionReferences();
      visible = false;
      error = null;
      stage = 'Generation cancelled';
      notifyListeners();
      return;
    }

    // Do not interrupt the final Firestore commit transaction.
    if (cancelling || stage == 'Saving question set…') return;
    cancelling = true;
    stage = 'Cancelling question generation…';
    _cancellation?.cancel();
    notifyListeners();
  }

  // --- Private Helpers ---

  void _clearPausedCheckpoint() {
    final book = _book;
    final notes = _notes;
    final pages = _pages;
    final count = _count;
    final settings = _settings;
    if (book == null ||
        notes == null ||
        pages == null ||
        count == null ||
        settings == null) {
      return;
    }

    final uid = book.cloud ? FirebaseAuth.instance.currentUser?.uid : null;
    if (uid == null) return;

    final resumeKey =
        'resume-$uid-${notes.fingerprint}-${Notes.digest(jsonEncode([settings, count, pages.keys.toList()]))}';
    unawaited(book.prefs.remove(resumeKey));
  }

  void _clearSessionReferences() {
    _retryTimer?.cancel();
    _retryTimer = null;
    retryAfter = null;
    _notes = null;
    _pages = null;
    _settings = null;
    _book = null;
  }

  void _update(String value) {
    if (cancelling) return;
    stage = value;
    final match = RegExp(r'batch (\d+) of (\d+)').firstMatch(value);
    if (match != null) {
      totalBatches = int.parse(match.group(2)!);
      completedBatches = int.parse(match.group(1)!) - 1;
    }
    notifyListeners();
    unawaited(
      GenerationBackground.updateProgress(
        title: 'Generating Questions',
        body: value,
        completed: completedBatches,
        total: totalBatches,
      ),
    );
  }

  Future<void> _run() async {
    try {
      await GenerationBackground.start(
        title: 'Generating Questions',
        body: 'You can use other apps or lock your screen while your questions are being created.',
      );
      resultId = await Generation(_book!)
          .run(_notes!, _pages!, _count!, _settings!, _update, _cancellation!);
      completedBatches = totalBatches;
      stage = 'Question set ready for review';
      await GenerationBackground.notifyResult(
        title: 'Questions Ready',
        body: _notes?.name.isNotEmpty == true
            ? 'Your question set for "${_notes!.name}" is ready to review.'
            : 'Your generated question set is ready to review.',
      );
    } on GenerationCancelled {
      visible = false;
      stage = 'Generation cancelled';
      _notes = null;
      _pages = null;
      _settings = null;
    } catch (caughtError) {
      error = generationFailureMessage(caughtError);
      if (caughtError is GenerationQuotaPause) {
        retryAfter = caughtError.until;
        _retryTimer = Timer(
          caughtError.until.difference(DateTime.now()),
          notifyListeners,
        );
      }
      stage = 'Generation paused';
      await GenerationBackground.notifyResult(
        title: 'Question Generation Failed',
        body:
            error ??
            'Could not finish generating questions. Open AskAgain to retry.',
      );
    } finally {
      try {
        await GenerationBackground.stop();
      } catch (_) {}
      running = false;
      cancelling = false;
      _cancellation = null;
      notifyListeners();
    }
  }
}
