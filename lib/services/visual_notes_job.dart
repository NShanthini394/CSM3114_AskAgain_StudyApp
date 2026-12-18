import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/notebook.dart';
import '../data/visual_summary.dart';
import 'generation_background.dart';
import 'generation_cancellation.dart';
import 'generation_input.dart';
import 'generation_quota.dart';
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
  DateTime? retryAfter;
  Timer? _retryTimer;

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
  List<Map<String, dynamic>?> _sections = [];
  int? _failedSection;
  bool _combineFailed = false;

  double? get progress => totalRequests == 0
      ? null
      : (completedRequests / totalRequests).clamp(0.0, 1.0);
  String? get subject => _subject;
  String? get chapter => _chapter;
  String? get focus => _focus;
  String? get sourceName => _notes?.name;
  String? get sourceFingerprint => _notes?.fingerprint;
  List<int> get sourcePages => (_pages?.keys.toList() ?? <int>[])..sort();
  bool get canRetry => !running && (_failedSection != null || _combineFailed);
  bool get coolingDown => retryAfter?.isAfter(DateTime.now()) ?? false;
  String? get retryMessage => coolingDown
      ? 'Retry is available after ${retryAfter!.toLocal().toString().substring(0, 16)}.'
      : null;

  VisualSummary? get partialResult {
    final parts = _sections.whereType<Map<String, dynamic>>().toList();
    if (parts.isEmpty) return null;
    final nodes = <VisualSummaryNode>[];
    final links = <VisualSummaryLink>[];
    for (final part in parts) {
      final summary = VisualSummary.fromMap(part);
      nodes.addAll(summary.nodes);
      links.addAll(summary.links);
    }
    final labels = nodes.map((node) => node.label).toSet();
    return VisualSummary(
      title: parts.length == 1
          ? VisualSummary.fromMap(parts.first).title
          : 'Partial notes',
      takeaway: 'These notes contain the sections completed so far. You can review them now or retry the remaining section.',
      style: _style ?? 'Concept map',
      nodes: nodes,
      links: links
          .where((link) => labels.contains(link.from) && labels.contains(link.to))
          .toList(),
    );
  }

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
    _sections = List<Map<String, dynamic>?>.filled(
      visualSummaryChunks(pages).length,
      null,
    );
    _failedSection = null;
    _combineFailed = false;
    retryAfter = null;
    _retryTimer?.cancel();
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
    final generation = VisualSummaryGeneration(
      book: _book!,
      notes: _notes!,
      pages: _pages!,
      style: _style!,
      focus: _focus!,
      language: _language!,
      subjectName: _subjectName!,
      chapterName: _chapterName!,
      nodeLimit: _nodeLimit,
    );
    var activeSection = -1;
    var combining = false;
    try {
      await GenerationBackground.start();
      final sectionCount = _sections.length;
      for (var index = 0; index < sectionCount; index++) {
        if (_sections[index] != null) continue;
        activeSection = index;
        _update('Summarising source section ${index + 1} of $sectionCount…');
        _sections[index] = await generation.generateSection(
          index,
          _update,
          _cancellation!,
        );
        completedRequests = _sections.whereType<Map<String, dynamic>>().length;
        _failedSection = null;
        notifyListeners();
      }
      _combineFailed = false;
      completedRequests = sectionCount;
      notifyListeners();
      activeSection = -1;
      combining = true;
      result = await generation.combineSections(
        _sections.whereType<Map<String, dynamic>>().toList(),
        _update,
        _cancellation!,
      );
      completedRequests = totalRequests;
      stage = 'Your notes are ready to review.';
      _failedSection = null;
      _combineFailed = false;
    } on GenerationCancelled {
      stage = 'Notes creation cancelled.';
    } catch (e) {
      _failedSection = activeSection >= 0 ? activeSection : null;
      _combineFailed = combining;
      if (e is GenerationQuotaPause) retryAfter = e.until;
      if (e is GenerationQuotaPause) {
        _retryTimer?.cancel();
        _retryTimer = Timer(
          e.until.difference(DateTime.now()),
          notifyListeners,
        );
      }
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

  void retry() {
    if (!canRetry || coolingDown || _book == null || _notes == null) return;
    retryAfter = null;
    _retryTimer?.cancel();
    error = null;
    result = null;
    running = true;
    cancelling = false;
    stage = 'Retrying notes creation…';
    _cancellation = GenerationCancellation();
    notifyListeners();
    unawaited(_run());
  }

  void discard() {
    if (running) return;
    visible = false;
    result = null;
    error = null;
    retryAfter = null;
    _retryTimer?.cancel();
    _sections = [];
    _failedSection = null;
    _combineFailed = false;
    _book = null;
    _notes = null;
    _pages = null;
    notifyListeners();
  }

  void dismiss() {
    discard();
  }
}
