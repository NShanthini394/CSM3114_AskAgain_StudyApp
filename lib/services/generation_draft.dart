import 'dart:math' as math;

import '../data/answer_formats.dart';
import '../data/notebook.dart';

const _minQuoteLength = 6;
const _validDifficulties = {'Easy', 'Medium', 'Hard'};
const _validModes = {'Calculation', 'Statistics', 'Programming'};

// --- Quote & Question Normalization ---

/// Normalizes whitespace and casing for duplicate-question detection and exact
/// quote checks.
String normalizedQuestion(String text) =>
    text.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// Matches a quote against PDF/text source while tolerating common PDF
/// extraction artifacts (broken hyphens, subscripts across lines, dashes,
/// punctuation, or case differences).
bool matchesSourceQuote(String source, String quote) {
  final cleanQuote = quote.trim();
  if (cleanQuote.length < _minQuoteLength || source.trim().isEmpty) {
    return false;
  }
  if (normalizedQuestion(source).contains(normalizedQuestion(cleanQuote))) {
    return true;
  }

  final looseSource = _normalizeQuoteLoose(source);
  if (looseSource.isEmpty) return false;

  // Quotes containing ellipses are verified by matching every non-trivial segment.
  final parts = cleanQuote
      .split(RegExp(r'\.{3,}|…'))
      .map(_normalizeQuoteLoose)
      .where((part) => part.length >= _minQuoteLength)
      .toList();
  if (parts.isEmpty) {
    final looseQuote = _normalizeQuoteLoose(cleanQuote);
    return looseQuote.length >= _minQuoteLength &&
        looseSource.contains(looseQuote);
  }
  return parts.every(looseSource.contains);
}

// --- Draft Validation & Construction ---

/// Validates a raw AI-generated draft and converts it into a [StudyRecord].
///
/// Accepts only a question that can be traced to an exact source passage.
/// Generation never marks a draft as approved for revision.
StudyRecord? buildGeneratedQuestion(
  Object? draft,
  Map<int, String> sourcePages,
  Set<String> seen,
  StudyRecord settings,
  String documentId,
  int index,
) {
  if (draft is! Map) return null;
  final row = StudyRecord.from(draft);

  final prompt = row['prompt'];
  final answer = row['answer'];
  final quote = row['evidence'];
  if (prompt is! String ||
      prompt.trim().isEmpty ||
      answer is! String ||
      answer.trim().isEmpty ||
      quote is! String ||
      quote.trim().length < _minQuoteLength ||
      seen.contains(normalizedQuestion(prompt))) {
    return null;
  }

  final hintedPage = int.tryParse(row['page']?.toString() ?? '');
  final resolvedPage = _resolveQuotePage(hintedPage, quote, sourcePages);
  if (resolvedPage == null) return null;

  final rawFormat = row['responseFormat'];
  final responseFormat = responseFormats.contains(rawFormat)
      ? rawFormat as String
      : 'Written answer';
  final structured = <String, dynamic>{
    'prompt': prompt,
    'responseFormat': responseFormat,
    if (rawFormat == 'Fill in the blanks') 'blanks': row['blanks'],
    if (rawFormat == 'Matching') 'pairs': row['pairs'],
    'numeric': row['numeric'],
    'tolerance': row['tolerance'] ?? 0,
  };
  if (validateResponse(structured) != null) return null;

  final rawType = row['type'];
  final type = rawType is String && rawType.trim().isNotEmpty
      ? rawType
      : 'Explanation';

  return {
    'responseFormat': responseFormat,
    if (rawFormat == 'Fill in the blanks') 'blanks': row['blanks'],
    if (rawFormat == 'Matching') 'pairs': row['pairs'],
    'type': type,
    'prompt': prompt.trim(),
    'answer': answer.trim(),
    'page': resolvedPage,
    'evidence': quote.trim(),
    'topic': row['topic'] is String ? row['topic'] : 'General',
    'difficulty': _validDifficulties.contains(row['difficulty'])
        ? row['difficulty']
        : 'Medium',
    'numeric': double.tryParse(row['numeric']?.toString() ?? ''),
    'tolerance': math.max(
      0,
      double.tryParse(row['tolerance']?.toString() ?? '') ?? 0,
    ),
    'unit': row['unit'] is String ? row['unit'] : '',
    'id': '$documentId-$index',
    'kind': 'question',
    'mode': _validModes.contains(row['mode']) ? row['mode'] : 'Theory',
    'document': documentId,
    'subject': settings['subject'],
    'chapter': settings['chapter'] ?? '',
    'suggestedChapter': row['chapterName'] is String ? row['chapterName'] : '',
    'approved': false,
    'due': today(),
  };
}

// --- Private Helpers ---

String _normalizeQuoteLoose(String text) => text
    .replaceAll('\u00AD', '')
    .replaceAll('\uFFFD', ' ')
    .replaceAll(RegExp(r'[“”]'), '"')
    .replaceAll(RegExp(r'[‘’]'), "'")
    .replaceAll(RegExp(r'[—–‐‑‒]'), '-')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim()
    .toLowerCase();

/// Verifies [quote] against [hintedPage] first, falling back to scanning all
/// [sourcePages] when the model cites an adjacent or shifted page number.
int? _resolveQuotePage(
  int? hintedPage,
  String quote,
  Map<int, String> sourcePages,
) {
  if (hintedPage != null &&
      matchesSourceQuote(sourcePages[hintedPage] ?? '', quote)) {
    return hintedPage;
  }
  for (final entry in sourcePages.entries) {
    if (matchesSourceQuote(entry.value, quote)) {
      return entry.key;
    }
  }
  return null;
}
