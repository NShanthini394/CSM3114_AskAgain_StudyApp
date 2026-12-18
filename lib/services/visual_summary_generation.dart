import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';

import '../data/notebook.dart';
import '../data/study_rules.dart';
import '../data/visual_summary.dart';
import 'generation_cancellation.dart';
import 'generation.dart';
import 'generation_quota.dart';
import 'source_notes.dart';

const visualSummaryChunkCharacters = 22000;
const visualSummaryMinimumNodeLimit = 8;
const visualSummaryMaximumNodeLimit = 60;

/// Estimates how many useful study points the selected source can support.
/// This is deliberately a target, not a promise: the model may return fewer
/// points when the source is repetitive or does not contain enough evidence.
int visualSummaryAutoNodeLimit(Map<int, String> pages) {
  if (pages.isEmpty) return 0;
  final characters = pages.values.fold<int>(
    0,
    (total, page) => total + math.min(page.length, 4000),
  );
  final byPages = (pages.length * .75).ceil();
  final byText = (characters / 1200).ceil();
  return math.max(
    visualSummaryMinimumNodeLimit,
    math.min(visualSummaryMaximumNodeLimit, math.max(byPages, byText)),
  );
}

class VisualSummaryPassage {
  const VisualSummaryPassage({
    required this.page,
    required this.part,
    required this.parts,
    required this.text,
  });

  final int page;
  final int part;
  final int parts;
  final String text;

  Map<String, Object> toMap() => {
    'page': page,
    'passage': part,
    'of': parts,
    'text': text,
  };
}

class VisualSummaryChunk {
  const VisualSummaryChunk(this.passages);

  final List<VisualSummaryPassage> passages;
  Set<int> get pages => passages.map((passage) => passage.page).toSet();
}

List<VisualSummaryChunk> visualSummaryChunks(Map<int, String> pages) {
  final chunks = <VisualSummaryChunk>[];
  var current = <VisualSummaryPassage>[];
  var characters = 0;
  for (final entry in pages.entries) {
    final segments = _splitPage(entry.value);
    for (var i = 0; i < segments.length; i++) {
      final passage = VisualSummaryPassage(
        page: entry.key,
        part: i + 1,
        parts: segments.length,
        text: segments[i],
      );
      if (current.isNotEmpty &&
          characters + passage.text.length > visualSummaryChunkCharacters) {
        chunks.add(VisualSummaryChunk(List.unmodifiable(current)));
        current = <VisualSummaryPassage>[];
        characters = 0;
      }
      current.add(passage);
      characters += passage.text.length;
    }
  }
  if (current.isNotEmpty) {
    chunks.add(VisualSummaryChunk(List.unmodifiable(current)));
  }
  return chunks;
}

List<String> _splitPage(String source) {
  final text = source.trim();
  if (text.isEmpty) return const [];
  const passageLimit = 4000;
  final segments = <String>[];
  var start = 0;
  while (start < text.length) {
    var end = start + passageLimit < text.length
        ? start + passageLimit
        : text.length;
    if (end < text.length) {
      final whitespace = text.lastIndexOf(RegExp(r'\s'), end);
      if (whitespace > start + passageLimit * .65) end = whitespace + 1;
    }
    segments.add(text.substring(start, end));
    start = end;
  }
  return segments;
}

int visualSummaryRequestCount(Map<int, String> pages) {
  final chunks = visualSummaryChunks(pages).length;
  if (chunks == 0) return 0;
  return chunks == 1 ? 1 : chunks + 1;
}

class VisualSummaryGeneration {
  VisualSummaryGeneration({
    required this.book,
    required this.notes,
    required this.pages,
    required this.style,
    required this.focus,
    required this.language,
    required this.subjectName,
    required this.chapterName,
    this.nodeLimit,
  });

  final Notebook book;
  final Notes notes;
  final Map<int, String> pages;
  final VisualSummaryStyle style;
  final String focus;
  final String language;
  final String subjectName;
  final String chapterName;
  final int? nodeLimit;

  int get targetNodeLimit => (nodeLimit ?? visualSummaryAutoNodeLimit(pages))
      .clamp(visualSummaryMinimumNodeLimit, visualSummaryMaximumNodeLimit)
      .toInt();

  Future<VisualSummary> generate(
    void Function(String) status,
    GenerationCancellation cancellation,
  ) async {
    _checkPlan();
    final chunks = visualSummaryChunks(pages);
    final extracted = <Map<String, dynamic>>[];
    for (var i = 0; i < chunks.length; i++) {
      extracted.add(
        await generateSection(i, status, cancellation),
      );
    }
    return combineSections(extracted, status, cancellation);
  }

  /// Generates one source section. The result can be checkpointed by the job
  /// before the next section is requested.
  Future<Map<String, dynamic>> generateSection(
    int index,
    void Function(String) status,
    GenerationCancellation cancellation,
  ) async {
    _checkPlan();
    final chunks = visualSummaryChunks(pages);
    if (index < 0 || index >= chunks.length) {
      throw StateError('The requested notes section is no longer available.');
    }
    final target = targetNodeLimit;
    final sectionLimit = chunks.length == 1
        ? target
        : math.max(3, (target / chunks.length).ceil() + 2);
    cancellation.throwIfCancelled();
    status('Summarising source section ${index + 1} of ${chunks.length}…');
    await _reserveRequest(cancellation);
    final data = await cancellation.untilCancelled(
      _ask(_batchPrompt(chunks[index], index + 1, chunks.length)),
    );
    final validated = _validate(
      data,
      chunks[index].pages,
      chunkLimit: sectionLimit,
    );
    if (validated.nodes.isEmpty) {
      throw StateError(
        'The notes did not produce any summary points with verifiable source quotes. Try a clearer or narrower selection.',
      );
    }
    return validated.toMap();
  }

  /// Combines already checkpointed sections. This is separate so a failed
  /// final combine can be retried without repeating section requests.
  Future<VisualSummary> combineSections(
    List<Map<String, dynamic>> extracted,
    void Function(String) status,
    GenerationCancellation cancellation,
  ) async {
    _checkPlan();
    final chunks = visualSummaryChunks(pages);
    if (extracted.length != chunks.length) {
      throw StateError('All source sections must finish before combining notes.');
    }
    final target = targetNodeLimit;
    if (chunks.length == 1) return VisualSummary.fromMap(extracted.single);

    cancellation.throwIfCancelled();
    status('Combining source sections into one visual…');
    await _reserveRequest(cancellation);
    final combined = await cancellation.untilCancelled(
      _ask(_finalPrompt(extracted, target)),
    );
    final result = _validate(
      combined,
      pages.keys.toSet(),
      chunkLimit: target,
    );
    if (result.nodes.isEmpty) {
      throw StateError(
        'The combined summary had no verifiable source quotes. Try selecting fewer pages.',
      );
    }
    return result;
  }

  void _checkPlan() {
    if (!book.cloud) {
      throw StateError(
        'AI summaries require the Firebase-connected AskAgain build.',
      );
    }
    if (pages.isEmpty || pages.length > 80) {
      throw StateError('Choose between 1 and 80 readable source pages.');
    }
    final chunks = visualSummaryChunks(pages);
    if (chunks.isEmpty) throw StateError('No readable note text was selected.');
    final calls = chunks.length == 1 ? 1 : chunks.length + 1;
    if (calls > dailyGenerationRequestAllowance) {
      throw StateError(
        'This selection needs about $calls AI requests. AskAgain allows '
        '$dailyGenerationRequestAllowance per day for this account. Choose '
        'fewer pages.',
      );
    }
  }

  Future<void> _reserveRequest(GenerationCancellation cancellation) async {
    cancellation.throwIfCancelled();
    final usage = book.collection.doc(
      'usage-${today(DateTime.now().toUtc()).replaceAll('-', '')}',
    );
    await FirebaseFirestore.instance.runTransaction((tx) async {
      final snapshot = await tx.get(usage);
      final used = snapshot.data()?['requests'] as int? ?? 0;
      if (!withinDailyGenerationAllowance(
        usedRequests: used,
        requestedRequests: 1,
        requestedPages: pages.length,
        requestedQuestions: 1,
      )) {
        throw StateError(
          'Today’s AskAgain AI request allowance is used. Choose fewer pages or try again tomorrow.',
        );
      }
      tx.set(usage, {
        'id': usage.id,
        'kind': 'usage',
        'requests': FieldValue.increment(1),
      }, SetOptions(merge: true));
    });
    cancellation.throwIfCancelled();
  }

  Future<Map<String, dynamic>> _ask(String prompt) async {
    final nodeSchema = Schema.object(
      properties: {
        'label': Schema.string(),
        'frontQuestion': Schema.string(),
        'detail': Schema.string(),
        'sourcePage': Schema.integer(),
        'evidence': Schema.string(),
        'group': Schema.string(),
      },
    );
    final linkSchema = Schema.object(
      properties: {
        'from': Schema.string(),
        'to': Schema.string(),
        'relation': Schema.string(),
      },
    );
    final model = FirebaseAI.googleAI().generativeModel(
      model: Generation.modelName,
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        responseSchema: Schema.object(
          properties: {
            'title': Schema.string(),
            'takeaway': Schema.string(),
            'nodes': Schema.array(items: nodeSchema),
            'links': Schema.array(items: linkSchema),
          },
        ),
      ),
      systemInstruction: Content.system(
        'Create accurate, student-friendly visual study summaries from supplied '
        'notes only. Do not invent facts or page numbers. Each node must include '
        'one exact, continuous source quote and the page number that contains it. '
        'Use plain, everyday language and short sentences. Keep important technical '
        'terms from the source, then explain each unfamiliar term simply the first '
        'time it appears. Avoid inflated wording, unnecessary jargon, and fancy '
        'synonyms. Keep explanations concise and readable. Return only the requested JSON object.',
      ),
    );
    late final GenerateContentResponse response;
    try {
      response = await model
          .generateContent([Content.text(prompt)])
          .timeout(const Duration(seconds: 180));
    } catch (error) {
      final message = error.toString();
      if (RegExp(
        r'quota|rate.?limit|resource.?exhausted|\b429\b',
        caseSensitive: false,
      ).hasMatch(message)) {
        throw GenerationQuotaPause.fromMessage(message, DateTime.now());
      }
      rethrow;
    }
    final raw = response.text?.trim() ?? '';
    if (raw.isEmpty) throw StateError('The AI returned an empty summary.');
    final cleaned = raw
        .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
        .replaceFirst(RegExp(r'\s*```$'), '');
    final decoded = jsonDecode(cleaned);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('The AI returned an invalid summary.');
    }
    return decoded;
  }

  String _batchPrompt(VisualSummaryChunk source, int index, int total) => [
    if (total == 1)
      'Create one complete visual summary from this source section.'
    else
      'Summarise source section $index of $total for a later combined visual.',
    'Source document: ${notes.name}.',
    'Subject: $subjectName. Chapter: $chapterName.',
    if (focus.trim().isNotEmpty) 'Focus on: ${focus.trim()}.',
    'Language: $language.',
    'Preferred explanation depth: ${profileExplanationDepth(book.profile)}. '
    '${explanationDepthInstruction(book.profile)}',
    'Visual style: $style. Follow only the matching layout instructions below.',
    if (style == 'Process')
      'Process steps: show events or actions in the order they happen. Give each node a short numbered step label, explain one step in plain language, and use links only to show sequence or dependency. Do not turn an unordered topic into a process.',
    if (style == 'Compare')
      'Compare ideas: choose two main ideas that the source actually compares. For every node, label is the shared comparison feature, group is the exact name of one side being compared, and detail is a short value for that side. Include matching nodes for both sides under every feature so the points can form table columns. Use compact phrases, not paragraphs. Do not invent a comparison if the source does not make one.',
    if (style == 'Concept map')
      'Concept map: make nodes for the main idea and its supporting concepts. Use short labels and useful links whose relation says how two concepts connect (such as causes, includes, or depends on). Do not arrange the nodes as steps or comparison sides.',
    'Return at most ${total == 1 ? targetNodeLimit : math.max(3, (targetNodeLimit / total).ceil() + 2)} distinct useful nodes. Each node has a short label, frontQuestion (a clear, simple question of 8 to 18 words that gives enough context to answer; do not use the label alone), detail of one plain-language sentence at the requested depth, sourcePage, evidence (an exact continuous quote of 8 to 25 words copied from that page, under 220 characters), and group (use the exact comparison side for Compare; otherwise a short topic group).',
    if (total > 1) 'For this extraction stage, links can be an empty array.',
    'Include a short title and takeaway.',
    'Numbered source passages: ${jsonEncode(source.passages.map((passage) => passage.toMap()).toList())}',
  ].join('\n');

  String _finalPrompt(List<Map<String, dynamic>> parts, int target) => [
    'Combine these section summaries into one coherent visual study summary.',
    'Subject: $subjectName. Chapter: $chapterName.',
    if (focus.trim().isNotEmpty) 'Focus on: ${focus.trim()}.',
    'Visual style: $style. Language: $language.',
    'Preferred explanation depth: ${profileExplanationDepth(book.profile)}. '
        'Adjust each node’s detail and wording to this preference while keeping all claims supported by the source.',
    'Create at most $target nodes. Remove repetition but preserve the important ideas across the whole selected source. Use plain language, short sentences, and explain unfamiliar technical terms simply while preserving the source term.',
    'Give every node a separate frontQuestion: a clear, simple question of 8 to 18 words that gives enough context to answer. Never use a technical label by itself as the question.',
    if (style == 'Process')
      'Process steps: preserve the true sequence, number each step, and use links only for sequence or dependency.',
    if (style == 'Compare')
      'Compare ideas: keep each label as a shared feature, group as one of the exact two side names, and detail as a short table cell. Include both sides for every feature. Do not write long paragraphs or invent missing facts.',
    if (style == 'Concept map')
      'Concept map: keep a central idea and supporting concepts, and add links whose relation explains how connected ideas relate. Do not number nodes as steps or group them as comparison sides.',
    'Keep each evidence quote and sourcePage from the supplied section summaries unchanged. Use no new facts, quotes, or page numbers. Return a short title and takeaway.',
    'Section summaries: ${jsonEncode(parts)}',
  ].join('\n');

  VisualSummary _validate(
    Map<String, dynamic> data,
    Set<int> allowedPages, {
    required int chunkLimit,
  }) {
    final nodes = <VisualSummaryNode>[];
    for (final raw in data['nodes'] as List? ?? const []) {
      if (raw is! Map) continue;
      final pageValue = raw['sourcePage'];
      final page = pageValue is num ? pageValue.toInt() : -1;
      final evidence = raw['evidence']?.toString().trim() ?? '';
      final source = pages[page];
      if (!allowedPages.contains(page) ||
          source == null ||
          evidence.length < 12 ||
          evidence.length > 280 ||
          !_containsQuote(source, evidence)) {
        continue;
      }
      final label = raw['label']?.toString().trim() ?? '';
      final detail = raw['detail']?.toString().trim() ?? '';
      if (label.isEmpty || detail.isEmpty) continue;
      nodes.add(
        VisualSummaryNode(
          label: label,
          frontQuestion: raw['frontQuestion']?.toString().trim() ?? '',
          detail: detail,
          sourcePage: page,
          evidence: evidence,
          group: raw['group']?.toString().trim() ?? '',
        ),
      );
      if (nodes.length >= chunkLimit) break;
    }
    final labels = nodes.map((node) => node.label).toSet();
    final links = <VisualSummaryLink>[];
    for (final raw in data['links'] as List? ?? const []) {
      if (raw is! Map) continue;
      final link = VisualSummaryLink.fromMap(raw);
      if (labels.contains(link.from) &&
          labels.contains(link.to) &&
          link.relation.isNotEmpty) {
        links.add(link);
      }
    }
    return VisualSummary(
      title: _cleanText(data['title']?.toString(), 100, 'Visual summary'),
      takeaway: _cleanText(data['takeaway']?.toString(), 500, ''),
      style: style,
      nodes: nodes,
      links: links,
    );
  }

  bool _containsQuote(String source, String quote) {
    String normalise(String value) => value
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'[“”]'), '"')
        .replaceAll(RegExp(r'[‘’]'), "'")
        .trim();
    return normalise(source).contains(normalise(quote));
  }

  String _cleanText(String? value, int max, String fallback) {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) return fallback;
    return clean.length <= max ? clean : clean.substring(0, max).trimRight();
  }
}
