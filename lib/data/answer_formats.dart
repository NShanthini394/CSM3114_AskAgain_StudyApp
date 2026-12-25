/// Supported question response formats, answer parsers, validation, and scoring.
library;

// --- Response Format Definitions ---

/// All response formats supported by revision and practice questions.
const responseFormats = [
  'Written answer',
  'Numerical answer',
  'Code answer',
  'Fill in the blanks',
  'Matching',
];

/// Resolves the effective response format for a [question] record, falling back
/// to legacy `mode` / `numeric` fields when `responseFormat` is absent.
String responseFormat(Map<String, dynamic> question) {
  final stored = question['responseFormat'];
  if (responseFormats.contains(stored)) return stored as String;
  if (question['mode'] == 'Programming') return 'Code answer';
  if (question['numeric'] != null) return 'Numerical answer';
  return 'Written answer';
}

// --- Parsing & Normalisation ---

/// Normalises an answer string for case- and whitespace-insensitive comparison.
String normaliseAnswer(String answer) =>
    answer.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Parses newline-delimited blank lines where `|` separates accepted synonyms.
List<List<String>> blankAnswers(String text) => text
    .trim()
    .split('\n')
    .map(
      (line) => line
          .split('|')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList(),
    )
    .toList();

/// Parses newline-delimited `left = right` pairs for matching questions.
List<Map<String, String>> matchingPairs(String text) =>
    text.trim().split('\n').map((line) {
      final separatorIndex = line.indexOf('=');
      if (separatorIndex < 0) return <String, String>{};
      return {
        'left': line.substring(0, separatorIndex).trim(),
        'right': line.substring(separatorIndex + 1).trim(),
      };
    }).toList();

// --- Validation ---

/// Validates format-specific fields on [question], returning an error message
/// or `null` when valid.
String? validateResponse(Map<String, dynamic> question) {
  switch (responseFormat(question)) {
    case 'Fill in the blanks':
      return _validateBlanks(question);
    case 'Matching':
      return _validateMatching(question);
    case 'Numerical answer':
      return _validateNumerical(question);
    default:
      return null;
  }
}

String? _validateBlanks(Map<String, dynamic> question) {
  final blankCount = RegExp(r'_{3,}')
      .allMatches(question['prompt']?.toString() ?? '')
      .length;
  final groups = question['blanks'];

  if (blankCount == 0) return 'Use ___ for each blank in the question.';
  if (groups is! List || groups.length != blankCount) {
    return 'Enter one answer line for each blank.';
  }
  for (final group in groups) {
    if (group is! List ||
        group.isEmpty ||
        group.any((value) => value is! String || value.trim().isEmpty)) {
      return 'Every blank needs at least one accepted answer.';
    }
  }
  return null;
}

String? _validateMatching(Map<String, dynamic> question) {
  final pairs = question['pairs'];
  if (pairs is! List || pairs.length < 2 || pairs.length > 10) {
    return 'Enter between 2 and 10 matching pairs.';
  }

  final seenLeft = <String>{};
  final seenRight = <String>{};
  for (final pair in pairs) {
    if (pair is! Map || pair['left'] is! String || pair['right'] is! String) {
      return 'Each line must use item = answer.';
    }
    final left = normaliseAnswer(pair['left'] as String);
    final right = normaliseAnswer(pair['right'] as String);
    if (left.isEmpty ||
        right.isEmpty ||
        !seenLeft.add(left) ||
        !seenRight.add(right)) {
      return 'Use distinct, non-empty items and answers.';
    }
  }
  return null;
}

String? _validateNumerical(Map<String, dynamic> question) {
  final target = double.tryParse(question['numeric']?.toString() ?? '');
  if (target == null || !target.isFinite) {
    return 'Enter a finite expected numerical value.';
  }
  final tolerance = double.tryParse(question['tolerance']?.toString() ?? '0');
  if (tolerance == null || !tolerance.isFinite || tolerance < 0) {
    return 'Enter a non-negative tolerance.';
  }
  return null;
}

// --- Scoring ---

/// Counts how many blank [responses] match at least one accepted answer.
int scoreBlanks(List<dynamic> groups, List<String> responses) {
  var score = 0;
  for (var i = 0; i < groups.length; i++) {
    if (i >= responses.length) continue;
    final submitted = normaliseAnswer(responses[i]);
    final matched = (groups[i] as List).any(
      (accepted) => normaliseAnswer(accepted.toString()) == submitted,
    );
    if (matched) score++;
  }
  return score;
}

/// Counts how many matching [pairs] were paired with their own index.
int scoreMatching(List<dynamic> pairs, Map<int, int> selected) =>
    List.generate(pairs.length, (i) => i).where((i) => selected[i] == i).length;
