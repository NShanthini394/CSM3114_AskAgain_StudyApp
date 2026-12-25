/// Practice session planning, shuffling, and recall progress helpers.
library;

import 'dart:math';

import 'answer_formats.dart';
import 'study_content.dart';

// --- Models ---

/// The generated queue of exercises for a single practice session.
class PracticePlan {
  const PracticePlan(
    this.questions,
    this.included,
    this.total, {
    this.message = '',
  });

  final List<ContentRecord> questions;
  final int included;
  final int total;
  final String message;
}

// --- Queue Shuffling & Transformation ---

/// Returns a shuffled copy of [source], rotating by one if the shuffle happens
/// to reproduce the exact [previous] (or original) ID ordering.
List<ContentRecord> shuffledContent(
  List<ContentRecord> source, {
  Random? random,
  List<String>? previous,
}) {
  final result = List<ContentRecord>.of(source)..shuffle(random ?? Random());
  final reference =
      previous ?? source.map((item) => item['id'].toString()).toList();

  final identicalOrder =
      result.length > 1 &&
      result.length == reference.length &&
      List.generate(
        result.length,
        (i) => result[i]['id'].toString() == reference[i],
      ).every((same) => same);

  if (identicalOrder) {
    result.add(result.removeAt(0));
  }
  return result;
}

/// Normalises a [question] record for written, code, or numerical practice.
ContentRecord writtenQuestion(ContentRecord question) {
  final format = responseFormat(question);
  return {
    ...question,
    'prompt': question['studyPrompt'] ?? question['prompt'],
    'responseFormat': format == 'Code answer' || format == 'Numerical answer'
        ? format
        : 'Written answer',
  };
}

// --- Practice Plan Builders ---

/// Builds a [PracticePlan] from [source] questions for the selected [mode].
PracticePlan buildPracticePlan(
  List<ContentRecord> source,
  String mode, {
  Random? random,
  List<String>? previous,
}) {
  if (mode == 'Written / problem solving') {
    return PracticePlan(
      shuffledContent(
        source,
        random: random,
        previous: previous,
      ).map(writtenQuestion).toList(),
      source.length,
      source.length,
    );
  }

  if (mode == 'Fill in the blanks') {
    return _buildBlankPlan(source, random: random, previous: previous);
  }

  return _buildMatchingPlan(source, random: random, previous: previous);
}

PracticePlan _buildBlankPlan(
  List<ContentRecord> source, {
  Random? random,
  List<String>? previous,
}) {
  final eligible = source.where((question) {
    final answer = question['answer'] as String? ?? '';
    return question['mode'] != 'Programming' &&
        question['numeric'] == null &&
        answer.length <= 1500 &&
        answerWords(answer).length >= 2;
  }).toList();

  final exercises =
      shuffledContent(eligible, random: random, previous: previous)
          .map(
            (question) => makeBlankExercise(
              question,
              suggestedBlanks(question['answer']),
            ),
          )
          .toList();

  return PracticePlan(
    exercises,
    eligible.length,
    source.length,
    message: eligible.length == source.length ? '' : 'Long answers, code and numerical problems stay available in written practice.',
  );
}

PracticePlan _buildMatchingPlan(
  List<ContentRecord> source, {
  Random? random,
  List<String>? previous,
}) {
  final seenPrompts = <String>{};
  final seenAnswers = <String>{};
  final eligible = <ContentRecord>[];

  for (final question in source) {
    final canonical = {
      ...question,
      'prompt': question['studyPrompt'] ?? question['prompt'],
    };
    if (!suitableForMatching(canonical)) continue;

    final prompt = (canonical['prompt'] as String).trim().toLowerCase();
    final answer = (canonical['answer'] as String).trim().toLowerCase();
    if (seenPrompts.contains(prompt) || seenAnswers.contains(answer)) continue;

    seenPrompts.add(prompt);
    seenAnswers.add(answer);
    eligible.add(canonical);
  }

  if (eligible.length < 2) {
    return PracticePlan(
      [],
      0,
      source.length,
      message: 'Matching needs at least two distinct short questions and answers. Try written practice.',
    );
  }

  final shuffled = shuffledContent(
    eligible,
    random: random,
    previous: previous,
  );

  // Partition into rounds of 2–4 pairs (splitting 5 into 3 + 2 to avoid a 1-pair tail).
  final rounds = <ContentRecord>[];
  var cursor = 0;
  while (cursor < eligible.length) {
    final remaining = eligible.length - cursor;
    final roundSize = remaining == 5 ? 3 : min(4, remaining);
    rounds.add(
      makeMatchingExercise(shuffled.sublist(cursor, cursor + roundSize)),
    );
    cursor += roundSize;
  }

  return PracticePlan(
    rounds,
    eligible.length,
    source.length,
    message: eligible.length == source.length ? '' : 'Long, numerical, code or duplicate items stay available in written practice.',
  );
}

// --- Recall Rating & Progress ---

/// Maps a 3-button recall choice (`0 = recalled`, `1 = partial`, `2 = forgot`)
/// to the spaced-repetition rating scale (`2`, `1`, `0`).
int recallRating(int choice) => switch (choice) {
  0 => 2,
  1 => 1,
  2 => 0,
  _ => throw ArgumentError.value(choice, 'choice'),
};

/// Computes clamped `[0.0, 1.0]` completion progress for a recall session.
double recallCompletion(int completed, int total) =>
    total <= 0 ? 0 : (completed / total).clamp(0.0, 1.0);
