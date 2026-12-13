import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/notebook.dart';
import '../data/visual_summary.dart';
import 'generation_background.dart';
import 'generation_cancellation.dart';
import 'generation_input.dart';
import 'source_notes.dart';
import 'visual_summary_generation.dart';

/// Keeps visual-note generation alive while the user moves around the app.
class VisualNotesJob extends ChangeNotifier {
  VisualNotesJob._();
  static final instance = VisualNotesJob._();

  bool visible = false;
  bool running = false;
  bool cancelling = false;
  String stage = '';
  String? error;
  VisualSummary? result;
  int completedRequests = 0;
  int totalRequests = 0;

  Notebook? _book;
  Notes? _notes;
  Map<int, String>? _pages;
  String? _subject;
  String? _chapter;
  String? _focus;
  String? _language;
  String? _subjectName;
  String? _chapterName;
  String? _style;
  int? _nodeLimit;
  GenerationCancellation? _cancellation;

  double? get progress => totalRequests == 0
      ? null
      : (completedRequests / totalRequests).clamp(0.0, 1.0);
  String? get subject => _subject;
  String? get chapter => _chapter;
  String? get focus => _focus;
  String? get sourceName => _notes?.name;
  String? get sourceFingerprint => _notes?.fingerprint;
  List<int> get sourcePages => (_pages?.keys.toList() ?? <int>[])..sort();

  bool start({
    required Notebook book,
    required Notes notes,
    required Map<int, String> pages,
    required String subject,
    required String chapter,
    required String style,
    required String focus,
    required String language,
    required String subjectName,
    required String chapterName,
    required int? nodeLimit,
  }) {
    if (visible) return false;
    _book = book;
    _notes = notes;
    _pages = Map.of(pages);
    _subject = subject;
    _chapter = chapter;
    _style = style;
    _focus = focus;
    _language = language;
    _subjectName = subjectName;
    _chapterName = chapterName;
    _nodeLimit = nodeLimit;
    _cancellation = GenerationCancellation();
    visible = true;
    running = true;
    cancelling = false;
    stage = 'Preparing your notes…';
    error = null;
    result = null;
    completedRequests = 0;
    totalRequests = visualSummaryRequestCount(pages);
    notifyListeners();
    unawaited(_run());
    return true;
  }

  void _update(String value) {
    if (cancelling) return;
    stage = value;
    final section = RegExp(r'source section (\d+) of (\d+)').firstMatch(value);
    if (section != null) {
      completedRequests = int.parse(section.group(1)!) - 1;
    } else if (value.startsWith('Combining source sections')) {
      completedRequests = totalRequests - 1;
    }
    notifyListeners();
  }

  Future<void> _run() async {
    try {
      await GenerationBackground.start();
      result = await VisualSummaryGeneration(
        book: _book!,
        notes: _notes!,
        pages: _pages!,
        style: _style!,
        focus: _focus!,
        language: _language!,
        subjectName: _subjectName!,
        chapterName: _chapterName!,
        nodeLimit: _nodeLimit,
      ).generate(_update, _cancellation!);
      completedRequests = totalRequests;
      stage = 'Your notes are ready to review.';
    } on GenerationCancelled {
      visible = false;
      stage = 'Notes creation cancelled.';
    } catch (e) {
      error = generationFailureMessage(e);
      stage = 'Notes creation paused.';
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

  void cancel() {
    if (!running || cancelling) return;
    cancelling = true;
    stage = 'Stopping after the current request…';
    _cancellation?.cancel();
    notifyListeners();
  }

  void dismiss() {
    if (running) return;
    visible = false;
    result = null;
    error = null;
    notifyListeners();
  }
}
