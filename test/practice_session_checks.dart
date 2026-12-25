// Standalone checks for practice session planning, shuffling, mode filtering,
// recall metrics, and study language normalization.

import 'dart:io';
import 'dart:math';

import 'package:askagain/data/practice_session.dart';
import 'package:askagain/data/study_content.dart';
import 'package:askagain/data/study_languages.dart';

void main() {
  var passedCount = 0;
  void check(bool passed, String label) {
    if (!passed) throw StateError(label);
    passedCount++;
    stdout.writeln('PASS $label');
  }

  List<ContentRecord> buildQuestionBank(int count) => List.generate(
    count,
    (index) => {
      'id': 'q$index',
      'subject': 's',
      'chapter': index.isEven ? 'c1' : 'c2',
      'prompt': 'What is item $index?',
      'answer': 'Definition of item $index.',
      'mode': 'Theory',
    },
  );

  // --- Written Practice & Shuffling ---
  final sourceBank = buildQuestionBank(10);
  final originalOrder = sourceBank.map((q) => q['id']).join(',');
  final writtenPlan = buildPracticePlan(
    sourceBank,
    'Written / problem solving',
    random: Random(7),
  );
  check(
    writtenPlan.included == 10 && writtenPlan.questions.length == 10,
    'Written practice includes every question in scope',
  );
  check(
    writtenPlan.questions.map((q) => q['id']).toSet().length == 10,
    'Shuffling never duplicates or drops questions',
  );
  check(
    sourceBank.map((q) => q['id']).join(',') == originalOrder,
    'Session preparation preserves the stored bank order',
  );

  final previousOrder = writtenPlan.questions
      .map((q) => q['id'].toString())
      .toList();
  final repeatedWrittenPlan = buildPracticePlan(
    sourceBank,
    'Written / problem solving',
    random: Random(7),
    previous: previousOrder,
  );
  check(
    repeatedWrittenPlan.questions.map((q) => q['id']).join(',') !=
        previousOrder.join(','),
    'Repeated sessions change order even when random output repeats',
  );
  check(
    buildPracticePlan(
          sourceBank.take(1).toList(),
          'Written / problem solving',
        ).questions.length ==
        1,
    'A one-question bank remains usable',
  );

  // --- Matching Round Grouping ---
  for (var count = 2; count <= 20; count++) {
    final plan = buildPracticePlan(
      buildQuestionBank(count),
      'Matching',
      random: Random(count),
    );
    final sourceIds = plan.questions
        .expand((q) => q['_sourceIds'] as List)
        .toList();
    check(
      sourceIds.length == count &&
          sourceIds.toSet().length == count &&
          plan.questions.every(
            (q) =>
                (q['pairs'] as List).length >= 2 &&
                (q['pairs'] as List).length <= 4,
          ),
      'Matching covers all $count questions in rounds of 2–4 without singleton rounds',
    );
  }

  final duplicateAnswerBank = [
    ...buildQuestionBank(3),
    {
      'id': 'duplicate',
      'prompt': 'Another question',
      'answer': 'Definition of item 0.',
      'subject': 's',
      'mode': 'Theory',
    },
  ];
  final matchingPlan = buildPracticePlan(duplicateAnswerBank, 'Matching');
  check(
    matchingPlan.included == 3 &&
        matchingPlan.total == 4 &&
        matchingPlan.message.isNotEmpty,
    'Excluded duplicate matching answers are reported',
  );
  check(
    buildPracticePlan(buildQuestionBank(1), 'Matching').questions.isEmpty,
    'One eligible question reports matching is unavailable',
  );

  // --- Fill in the Blanks Filtering ---
  final mixedBank = [
    ...buildQuestionBank(3),
    {
      'id': 'code',
      'subject': 's',
      'prompt': 'Write code',
      'answer': 'return item;',
      'mode': 'Programming',
    },
    {
      'id': 'num',
      'subject': 's',
      'prompt': 'Calculate',
      'answer': '42',
      'numeric': 42,
    },
  ];
  final blankPlan = buildPracticePlan(
    mixedBank,
    'Fill in the blanks',
    random: Random(12),
  );
  check(
    blankPlan.included == 3 &&
        blankPlan.total == 5 &&
        blankPlan.message.isNotEmpty,
    'Blank practice includes all suitable text answers and reports skipped code and calculations',
  );
  check(
    blankPlan.questions.every(
      (q) => q['prompt'].contains('___') && (q['blanks'] as List).isNotEmpty,
    ),
    'Every automatic blank exercise has its answer key',
  );

  final blankIds = blankPlan.questions.map((q) => q['id'].toString()).toList();
  final repeatedBlankPlan = buildPracticePlan(
    mixedBank,
    'Fill in the blanks',
    random: Random(12),
    previous: blankIds,
  );
  check(
    repeatedBlankPlan.questions.map((q) => q['id']).join(',') !=
        blankIds.join(','),
    'Filtered practice changes order between sessions',
  );

  // --- Chapter Scoping & Recall Metrics ---
  final chapterQuestions = scopedQuestions(sourceBank, 's', 'c1');
  check(
    buildPracticePlan(
      chapterQuestions,
      'Written / problem solving',
    ).questions.every((q) => q['chapter'] == 'c1'),
    'Chapter practice cannot include another chapter',
  );
  check(
    recallCompletion(5, 10) == .5 &&
        recallCompletion(10, 10) == 1 &&
        recallCompletion(0, 0) == 0,
    'Recall progress counts completed cards and handles empty sessions',
  );
  check(
    recallRating(0) == 2 && recallRating(1) == 1 && recallRating(2) == 0,
    'Three recall buttons map to scheduling ratings without declaring instant mastery',
  );
  check(
    writtenQuestion({
          'prompt': '___ is a term',
          'studyPrompt': 'Define the term',
          'answer': 'Example',
          'responseFormat': 'Fill in the blanks',
        })['prompt'] ==
        'Define the term',
    'Written practice uses the original question when available',
  );

  // --- Study Language Normalization ---
  check(
    normaliseStudyLanguage('Malay') == 'Bahasa Melayu' &&
        normaliseStudyLanguage('Chinese') == 'Simplified Chinese',
    'Existing language names migrate to the supported labels',
  );
  check(
    normaliseStudyLanguage('Same as notes') == 'Same as uploaded notes',
    'Legacy source-language preference remains valid',
  );
  check(
    availableStudyLanguages('French').contains('French') &&
        availableStudyLanguages('English').length == 5,
    'Legacy preferences remain available without duplicating supported languages',
  );

  stdout.writeln('$passedCount practice and language checks passed.');
}
