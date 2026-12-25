/// Study content filtering, derived exercise builders (blanks & matching),
/// interactive pair selection state, and revision session grouping.
library;

typedef ContentRecord = Map<String, dynamic>;

// --- Question Filtering ---

/// Returns questions whose `due` date is on or before [day] (`YYYY-MM-DD`).
List<ContentRecord> dueQuestions(
  Iterable<ContentRecord> questions,
  String day,
) => questions
    .where((question) => (question['due'] as String? ?? '').compareTo(day) <= 0)
    .toList();

/// Filters [questions] by optional [subject], [chapter], and [questionIds].
List<ContentRecord> scopedQuestions(
  Iterable<ContentRecord> questions,
  String? subject,
  String? chapter, {
  Set<String>? questionIds,
}) => questions
    .where(
      (question) =>
          (subject == null || question['subject'] == subject) &&
          (chapter == null || (question['chapter'] ?? '') == chapter) &&
          (questionIds == null || questionIds.contains(question['id'])),
    )
    .toList();

// --- Fill-in-the-Blanks Exercise Generation ---

final _answerWordPattern = RegExp(
  r"[\u4e00-\u9fff\u3400-\u4dbf]{2}|[\u4e00-\u9fff\u3400-\u4dbf]|[A-Za-z0-9\u00c0-\u024f\u0370-\u1fff]+(?:['’-][A-Za-z0-9\u00c0-\u024f\u0370-\u1fff]+)*",
);
final _cjkWordPattern = RegExp(r'^[\u4e00-\u9fff\u3400-\u4dbf]+$');

const _commonWords = {
  'a',
  'an',
  'the',
  'of',
  'to',
  'and',
  'or',
  'is',
  'are',
  'was',
  'were',
  'be',
  'in',
  'on',
  'for',
  'with',
  'it',
  'this',
  'that',
  'as',
  'by',
  'at',
};

/// Tokenises [text] into Latin/Unicode words and 1–2 character CJK segments.
List<RegExpMatch> answerWords(String text) =>
    _answerWordPattern.allMatches(text).toList();

/// Suggests up to two informative word indices in [text] to turn into blanks.
Set<int> suggestedBlanks(String text) {
  final words = answerWords(text);
  final candidates = List.generate(words.length, (i) => i).where((i) {
    final token = words[i].group(0)!;
    if (_cjkWordPattern.hasMatch(token)) return token.length >= 2;
    return token.length >= 3 && !_commonWords.contains(token.toLowerCase());
  }).toList();

  candidates.sort(
    (a, b) => words[b].group(0)!.length.compareTo(words[a].group(0)!.length),
  );

  if (candidates.isEmpty) {
    return words.isEmpty ? <int>{} : <int>{0};
  }
  return candidates.take(2).toSet();
}

/// Builds a derived fill-in-the-blanks exercise by replacing the [selected]
/// word indices of [question]'s answer with `___`.
ContentRecord makeBlankExercise(ContentRecord question, Set<int> selected) {
  final text = question['answer'] as String;
  final words = answerWords(text);
  if (selected.isEmpty || selected.any((i) => i < 0 || i >= words.length)) {
    throw ArgumentError('Choose at least one word.');
  }

  final sortedIndices = selected.toList()..sort();
  var cursor = 0;
  final promptBuffer = StringBuffer();
  final blanks = <List<String>>[];
  final blankAnswerRanges = <List<int>>[];

  for (final index in sortedIndices) {
    final word = words[index];
    promptBuffer
      ..write(text.substring(cursor, word.start))
      ..write('___');
    cursor = word.end;
    blanks.add([word.group(0)!]);
    blankAnswerRanges.add([word.start, word.end]);
  }
  promptBuffer.write(text.substring(cursor));

  return {
    ...question,
    'prompt': promptBuffer.toString(),
    'responseFormat': 'Fill in the blanks',
    'blanks': blanks,
    '_blankAnswerRanges': blankAnswerRanges,
    '_derived': true,
  };
}

// --- Matching Exercise Generation & Selection State ---

/// Whether [question] is short and non-code/non-numeric enough for matching.
bool suitableForMatching(ContentRecord question) =>
    (question['prompt'] as String? ?? '').trim().isNotEmpty &&
    (question['prompt'] as String).length <= 180 &&
    (question['answer'] as String? ?? '').trim().isNotEmpty &&
    (question['answer'] as String).length <= 220 &&
    question['mode'] != 'Programming' &&
    question['numeric'] == null;

/// Combines 2 to 6 distinct [questions] into a derived matching exercise.
ContentRecord makeMatchingExercise(List<ContentRecord> questions) {
  if (questions.length < 2 || questions.length > 6) {
    throw ArgumentError('Select 2 to 6 pairs.');
  }

  final seenPrompts = <String>{};
  final seenAnswers = <String>{};
  for (final question in questions) {
    if (!suitableForMatching(question) ||
        !seenPrompts.add((question['prompt'] as String).trim().toLowerCase()) ||
        !seenAnswers.add((question['answer'] as String).trim().toLowerCase())) {
      throw ArgumentError('Choose distinct short questions and answers.');
    }
  }

  final uniqueChapters = questions
      .map((question) => question['chapter'] ?? '')
      .toSet();

  return {
    ...questions.first,
    'chapter': uniqueChapters.length == 1
        ? questions.first['chapter'] ?? ''
        : '',
    'prompt': 'Match each question with its answer.',
    'responseFormat': 'Matching',
    'pairs': [
      for (final question in questions)
        {'left': question['prompt'], 'right': question['answer']},
    ],
    'answer': questions
        .map((question) => '${question['prompt']}\n${question['answer']}')
        .join('\n\n'),
    '_sourceIds': questions.map((question) => question['id']).toList(),
    '_derived': true,
  };
}

/// Tracks tap-to-pair selection state for a matching exercise.
class PairSelection {
  final Map<int, int> matches = {};
  int? activeLeft;

  /// Selects or unpairs the left-hand item at [index].
  void tapLeft(int index) {
    if (matches.remove(index) != null) {
      activeLeft = index;
      return;
    }
    activeLeft = activeLeft == index ? null : index;
  }

  /// Pairs the active left item with right-hand [index], or unpairs an existing
  /// match attached to [index] when no left item is active.
  void tapRight(int index) {
    final left = activeLeft;
    if (left != null) {
      matches.removeWhere((key, value) => value == index);
      matches[left] = index;
      activeLeft = null;
      return;
    }

    final owners = matches.keys.where((key) => matches[key] == index).toList();
    if (owners.isNotEmpty) {
      matches.remove(owners.first);
      activeLeft = owners.first;
    }
  }
}

// --- Revision History Grouping ---

DateTime _sessionTime(Object? timestamp, Object? date) =>
    DateTime.tryParse(timestamp?.toString() ?? '')?.toUtc() ??
    DateTime.tryParse(date?.toString() ?? '')?.toUtc() ??
    DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

/// Groups raw [attempts] into reverse-chronological revision session summaries.
List<ContentRecord> revisionSessions(Iterable<ContentRecord> attempts) {
  final grouped = <String, List<ContentRecord>>{};
  for (final attempt in attempts) {
    final runId =
        attempt['session'] as String? ?? 'legacy-${attempt['date'] ?? ''}';
    final key = '$runId-${attempt['subject']}-${attempt['chapter'] ?? ''}';
    (grouped[key] ??= []).add(attempt);
  }

  final sessions = <ContentRecord>[];
  for (final entry in grouped.entries) {
    final sortedAttempts = entry.value
      ..sort(
        (a, b) => _sessionTime(
          b['timestamp'],
          b['date'],
        ).compareTo(_sessionTime(a['timestamp'], a['date'])),
      );

    sessions.add({
      'id': entry.key,
      'subject': sortedAttempts.first['subject'],
      'chapter': sortedAttempts.first['chapter'],
      'timestamp':
          (sortedAttempts.first['timestamp'] ??
                  sortedAttempts.first['date'] ??
                  '')
              .toString(),
      'attempts': sortedAttempts,
      'needsPractice': sortedAttempts
          .where((attempt) => (attempt['rating'] ?? 0) < 2)
          .length,
    });
  }

  sessions.sort(
    (a, b) => _sessionTime(
      b['timestamp'],
      null,
    ).compareTo(_sessionTime(a['timestamp'], null)),
  );
  return sessions;
}
