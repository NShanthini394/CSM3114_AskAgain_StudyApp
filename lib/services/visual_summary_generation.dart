import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';

import '../data/notebook.dart';
import '../data/study_rules.dart';
import '../data/visual_summary.dart';
import 'generation.dart';
import 'generation_cancellation.dart';
import 'generation_draft.dart';
import 'generation_input.dart';
import 'generation_quota.dart';
import 'generation_response.dart';
import 'source_notes.dart';

const visualSummaryChunkCharacters = 14000;
const visualSummaryMinimumNodeLimit = 5;
const visualSummaryMaximumNodeLimit = 60;

const _passageCharacterLimit = 4000;
const _maxSourcePages = 80;
const _requestTimeout = Duration(seconds: 180);

// --- Chunking & Node Planning ---

/// Estimates a practical, logical number of study points/questions for the
/// selected source and the learner's preferred explanation depth.
int visualSummaryAutoNodeLimit(
  Map<int, String> pages, {
  String explanationDepth = defaultExplanationDepth,
}) {
  if (pages.isEmpty) return 0;

  final characters = pages.values.fold<int>(
    0,
    (total, page) => total + math.min(page.length, _passageCharacterLimit),
  );
  final (
    double perPage,
    int charsPerNode,
    int minNodes,
    int maxNodes,
  ) = switch (explanationDepth) {
    'Quick review' => (1.4, 1000, 5, 25),
    'In-depth' => (3.6, 380, 12, 60),
    _ => (2.4, 580, 8, 40),
  };

  final byPages = (pages.length * perPage).ceil();
  final byText = (characters / charsPerNode).ceil();
  return math.max(minNodes, math.min(maxNodes, math.max(byPages, byText)));
}

/// A single numbered excerpt from a source page included in a summary chunk.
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

/// A bounded group of [VisualSummaryPassage]s sent in one AI extraction call.
class VisualSummaryChunk {
  const VisualSummaryChunk(this.passages);

  final List<VisualSummaryPassage> passages;

  Set<int> get pages => passages.map((passage) => passage.page).toSet();
}

/// Splits [pages] into bounded [VisualSummaryChunk]s under
/// [visualSummaryChunkCharacters] each.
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

/// Returns the total AI request count (section extractions plus one combine
/// pass when there are multiple chunks).
int visualSummaryRequestCount(Map<int, String> pages) {
  final chunks = visualSummaryChunks(pages).length;
  if (chunks == 0) return 0;
  return chunks == 1 ? 1 : chunks + 1;
}

List<String> _splitPage(String source) {
  final text = source.trim();
  if (text.isEmpty) return const [];

  final segments = <String>[];
  var start = 0;
  while (start < text.length) {
    var end = start + _passageCharacterLimit < text.length
        ? start + _passageCharacterLimit
        : text.length;
    if (end < text.length) {
      final whitespace = text.lastIndexOf(RegExp(r'\s'), end);
      if (whitespace > start + _passageCharacterLimit * .65) {
        end = whitespace + 1;
      }
    }
    segments.add(text.substring(start, end));
    start = end;
  }
  return segments;
}

// --- Visual Summary Generation Service ---

/// Generates structured [VisualSummary] study notes from source pages via a
/// map-reduce pipeline (per-section extraction followed by optional combining),
/// validating every node against exact source quotes.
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

  static const _systemInstruction =
      'Create accurate, student-friendly visual study summaries from supplied '
      'notes only. Do not invent facts or page numbers. Each node must include '
      'one exact, continuous source quote and the page number that contains it. '
      'Use plain, everyday language and short sentences. Keep important technical '
      'terms from the source, then explain each unfamiliar term simply the first '
      'time it appears. Avoid inflated wording, unnecessary jargon, and fancy '
      'synonyms. Keep explanations concise and readable. Return only the requested JSON object.';
  static final _quotaErrorPattern = RegExp(
    r'quota|rate.?limit|resource.?exhausted|\b429\b',
    caseSensitive: false,
  );

  final Notebook book;
  final Notes notes;
  final Map<int, String> pages;
  final VisualSummaryStyle style;
  final String focus;
  final String language;
  final String subjectName;
  final String chapterName;
  final int? nodeLimit;

  bool _guestTrialChecked = false;

  /// Clamped target node count derived from [nodeLimit] or auto-estimated from
  /// [pages] and the learner's explanation-depth preference.
  int get targetNodeLimit =>
      (nodeLimit ??
              visualSummaryAutoNodeLimit(
                pages,
                explanationDepth: profileExplanationDepth(book.profile),
              ))
          .clamp(visualSummaryMinimumNodeLimit, visualSummaryMaximumNodeLimit)
          .toInt();

  // --- Public API ---

  /// Runs all section extractions and combines them into one [VisualSummary].
  Future<VisualSummary> generate(
    void Function(String) status,
    GenerationCancellation cancellation,
  ) async {
    _checkPlan();
    final chunks = visualSummaryChunks(pages);
    final extracted = <Map<String, dynamic>>[];
    for (var i = 0; i < chunks.length; i++) {
      extracted.add(await generateSection(i, status, cancellation));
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

    final data = await _requestWithRetry(
      prompt: _batchPrompt(chunks[index], index + 1, chunks.length),
      initialStatus:
          'Summarising source section ${index + 1} of ${chunks.length}…',
      retryStatus: 'Retrying source section ${index + 1} of ${chunks.length}…',
      status: status,
      cancellation: cancellation,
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
      throw StateError(
        'All source sections must finish before combining notes.',
      );
    }

    final target = targetNodeLimit;
    if (chunks.length == 1) {
      return VisualSummary.fromMap(extracted.single);
    }

    final combined = await _requestWithRetry(
      prompt: _finalPrompt(extracted, target),
      initialStatus: 'Combining source sections into one visual…',
      retryStatus: 'Combining source sections (retrying)…',
      status: status,
      cancellation: cancellation,
    );

    final result = _validate(combined, pages.keys.toSet(), chunkLimit: target);
    if (result.nodes.isEmpty) {
      throw StateError(
        'The combined summary had no verifiable source quotes. Try selecting fewer pages.',
      );
    }
    return result;
  }

  // --- Plan & Quota Enforcement ---

  void _checkPlan() {
    if (!book.cloud) {
      throw StateError(
        'AI summaries require the Firebase-connected AskAgain build.',
      );
    }
    final pause = Generation.currentPause(book);
    if (pause != null) throw pause;
    if (book.guest && book.guestTrialUsed) {
      throw StateError(
        'Your guest AI trial is complete. Sign in to generate more notes.',
      );
    }
    if (pages.isEmpty || pages.length > _maxSourcePages) {
      throw StateError('Choose between 1 and 80 readable source pages.');
    }

    final chunks = visualSummaryChunks(pages);
    if (chunks.isEmpty) {
      throw StateError('No readable note text was selected.');
    }
    final calls = chunks.length == 1 ? 1 : chunks.length + 1;
    if (calls > dailyGenerationRequestAllowance) {
      throw StateError(
        'This selection needs about $calls AI requests. AskAgain allows '
        '$dailyGenerationRequestAllowance per day for this account. Choose '
        'fewer pages.',
      );
    }
  }

  DocumentReference<Map<String, dynamic>> _usageDoc() => book.collection.doc(
    'usage-${today(DateTime.now().toUtc()).replaceAll('-', '')}',
  );

  Future<void> _checkAllowance(GenerationCancellation cancellation) async {
    cancellation.throwIfCancelled();
    final usage = _usageDoc();
    final trialDoc = book.collection.doc('guest-trial');

    await FirebaseFirestore.instance.runTransaction((tx) async {
      if (book.guest && !_guestTrialChecked) {
        final trial = await tx.get(trialDoc);
        if (trial.exists) {
          throw StateError(
            'Your guest AI trial is complete. Sign in to generate more notes.',
          );
        }
      }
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
    });
    cancellation.throwIfCancelled();
  }

  Future<void> _recordRequestUsage() async {
    final usage = _usageDoc();
    final trialDoc = book.collection.doc('guest-trial');

    await FirebaseFirestore.instance.runTransaction((tx) async {
      tx.set(usage, {
        'id': usage.id,
        'kind': 'usage',
        'requests': FieldValue.increment(1),
      }, SetOptions(merge: true));
      if (book.guest && !_guestTrialChecked) {
        tx.set(trialDoc, {
          'id': 'guest-trial',
          'kind': 'trial',
          'source': 'visual-notes',
        });
      }
    });
    _guestTrialChecked = true;
  }

  // --- AI Requests & Prompt Construction ---

  Future<Map<String, dynamic>> _requestWithRetry({
    required String prompt,
    required String initialStatus,
    required String retryStatus,
    required void Function(String) status,
    required GenerationCancellation cancellation,
  }) async {
    await _checkAllowance(cancellation);
    final result = await runWithModelFallback<Map<String, dynamic>>(
      models: Generation.modelChain,
      wait: (delay) => cancellation.untilCancelled(Future<void>.delayed(delay)),
      onAttempt: (model, pass, usingFallback) {
        if (usingFallback) {
          status('AI busy — trying backup model…');
        } else {
          status(pass == 0 ? initialStatus : retryStatus);
        }
      },
      run: (activeModel) =>
          cancellation.untilCancelled(_ask(prompt, modelName: activeModel)),
    );
    await _recordRequestUsage();
    return result;
  }

  Future<Map<String, dynamic>> _ask(
    String prompt, {
    required String modelName,
  }) async {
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
      model: modelName,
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
        thinkingConfig: modelName.startsWith('gemini-3.')
            ? ThinkingConfig.withThinkingLevel(ThinkingLevel.low)
            : null,
      ),
      systemInstruction: Content.system(_systemInstruction),
    );

    final GenerateContentResponse response;
    try {
      response = await model
          .generateContent([Content.text(prompt)])
          .timeout(_requestTimeout);
    } catch (error) {
      final message = error.toString();
      if (_quotaErrorPattern.hasMatch(message)) {
        final pause = GenerationQuotaPause.fromMessage(message, DateTime.now());
        await Generation.recordPause(book, pause);
        throw pause;
      }
      rethrow;
    }

    final raw = response.text?.trim() ?? '';
    if (raw.isEmpty) {
      throw StateError('The AI returned an empty summary.');
    }
    return parseGenerationJsonObject(raw);
  }

  String _batchPrompt(VisualSummaryChunk source, int index, int total) {
    final depth = profileExplanationDepth(book.profile);
    final depthRule = explanationDepthInstruction(book.profile);
    final maxNodes = total == 1
        ? targetNodeLimit
        : math.max(4, (targetNodeLimit / total).ceil() + 3);
    final minNodes = math.max(3, (maxNodes * 0.75).floor());

    return [
      if (total == 1)
        'Create one complete visual study set from this source section.'
      else
        'Summarise source section $index of $total for a later combined study set.',
      'Source document: ${notes.name}.',
      'Subject: $subjectName. Chapter: $chapterName.',
      if (focus.trim().isNotEmpty) 'Focus on: ${focus.trim()}.',
      'Language: $language.',
      'Preferred explanation depth: $depth. $depthRule',
      'Visual style: $style. Follow only the matching layout instructions below.',
      if (style == 'Process') 'Process steps: show events or actions in the order they happen. Give each node a short numbered step label, explain one step in plain language, and use links only to show sequence or dependency. Do not turn an unordered topic into a process.',
      if (style == 'Compare') 'Compare ideas: choose two main ideas that the source actually compares. For every node, label is the shared comparison feature, group is the exact name of one side being compared, and detail is a short value for that side. Include matching nodes for both sides under every feature so the points can form table columns. Use compact phrases, not paragraphs. Do not invent a comparison if the source does not make one.',
      if (style == 'Concept map') 'Concept map: make nodes for the main idea and its supporting concepts. Use short labels and useful links whose relation says how two concepts connect (such as causes, includes, or depends on). Do not arrange the nodes as steps or comparison sides.',
      'Generate between $minNodes and $maxNodes distinct, non-overlapping nodes (aiming for about $maxNodes) covering all major sections, concepts, and pages in the supplied text — do not stop early after only 2 or 3 points when the source covers more ideas.',
      if (style == 'Compare')
        'Each node has a short label, frontQuestion (a clear question of 8 to 18 words), detail (a compact comparison value at the requested depth), sourcePage, evidence (a short exact continuous quote of 6 to 25 words copied verbatim from that page, without altering spelling or punctuation), and group (the exact comparison side).'
      else
        'Each node has a short label, frontQuestion (a clear, specific flashcard question of 8 to 20 words that gives enough context to answer; never use the label alone), detail (the flashcard answer following the requested explanation depth: $depthRule), sourcePage, evidence (a short exact continuous quote of 6 to 25 words copied verbatim from that page, without altering spelling or punctuation), and group (a short topic group).',
      if (total > 1) 'For this extraction stage, links can be an empty array.',
      'Include a short title and takeaway.',
      'Numbered source passages: ${jsonEncode(source.passages.map((passage) => passage.toMap()).toList())}',
    ].join('\n');
  }

  String _finalPrompt(List<Map<String, dynamic>> parts, int target) {
    final depth = profileExplanationDepth(book.profile);
    final depthRule = explanationDepthInstruction(book.profile);
    final minNodes = math.max(4, (target * 0.75).floor());

    return [
      'Combine these section summaries into one coherent visual study set.',
      'Subject: $subjectName. Chapter: $chapterName.',
      if (focus.trim().isNotEmpty) 'Focus on: ${focus.trim()}.',
      'Visual style: $style. Language: $language.',
      'Preferred explanation depth: $depth. $depthRule',
      'Create between $minNodes and $target distinct nodes (aiming for about $target). Remove exact duplicates while preserving the important concepts across every section of the source. Use plain language, explain unfamiliar technical terms simply while keeping the source term, and format each node’s detail to match the requested explanation depth.',
      'Give every node a separate frontQuestion: a clear, specific question of 8 to 20 words that gives enough context to answer. Never use a technical label by itself as the question.',
      if (style == 'Process') 'Process steps: preserve the true sequence, number each step, and use links only for sequence or dependency.',
      if (style == 'Compare') 'Compare ideas: keep each label as a shared feature, group as one of the exact two side names, and detail as a short table cell. Include both sides for every feature. Do not write long paragraphs or invent missing facts.',
      if (style == 'Concept map') 'Concept map: keep a central idea and supporting concepts, and add links whose relation explains how connected ideas relate. Do not number nodes as steps or group them as comparison sides.',
      'Keep each evidence quote and sourcePage from the supplied section summaries unchanged. Use no new facts, quotes, or page numbers. Return a short title and takeaway.',
      'Section summaries: ${jsonEncode(parts)}',
    ].join('\n');
  }

  // --- Response Validation ---

  VisualSummary _validate(
    Map<String, dynamic> data,
    Set<int> allowedPages, {
    required int chunkLimit,
  }) {
    final nodes = <VisualSummaryNode>[];
    for (final raw in data['nodes'] as List? ?? const []) {
      final node = _parseValidatedNode(raw, allowedPages);
      if (node == null) continue;
      nodes.add(node);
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

  VisualSummaryNode? _parseValidatedNode(Object? raw, Set<int> allowedPages) {
    if (raw is! Map) return null;

    final evidence = raw['evidence']?.toString().trim() ?? '';
    if (evidence.length < 6 || evidence.length > 400) return null;

    final pageValue = raw['sourcePage'];
    final hintedPage = pageValue is num
        ? pageValue.toInt()
        : int.tryParse(pageValue?.toString() ?? '') ?? -1;
    final resolvedPage = _resolveEvidencePage(
      hintedPage,
      evidence,
      allowedPages,
    );
    if (resolvedPage == null) return null;

    final label = raw['label']?.toString().trim() ?? '';
    final detail = raw['detail']?.toString().trim() ?? '';
    if (label.isEmpty || detail.isEmpty) return null;

    return VisualSummaryNode(
      label: label,
      frontQuestion: raw['frontQuestion']?.toString().trim() ?? '',
      detail: detail,
      sourcePage: resolvedPage,
      evidence: evidence,
      group: raw['group']?.toString().trim() ?? '',
    );
  }

  int? _resolveEvidencePage(
    int hintedPage,
    String evidence,
    Set<int> allowedPages,
  ) {
    final hintedText = allowedPages.contains(hintedPage)
        ? pages[hintedPage]
        : null;
    if (hintedText != null && matchesSourceQuote(hintedText, evidence)) {
      return hintedPage;
    }

    for (final candidate in allowedPages) {
      final text = pages[candidate];
      if (text != null && matchesSourceQuote(text, evidence)) {
        return candidate;
      }
    }
    return null;
  }

  String _cleanText(String? value, int max, String fallback) {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) return fallback;
    return clean.length <= max ? clean : clean.substring(0, max).trimRight();
  }
}
