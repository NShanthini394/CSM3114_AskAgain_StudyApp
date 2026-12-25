// Standalone checks for daily revision due-queue filtering and practice plans.

import 'dart:io';

import 'package:askagain/data/practice_session.dart';
import 'package:askagain/data/study_content.dart';

void main() {
  void check(bool passed, String label) {
    if (!passed) throw StateError(label);
    stdout.writeln('PASS $label');
  }

  const todayDate = '2026-11-20';
  final questionBank = <ContentRecord>[
    {
      'id': 'overdue',
      'subject': 's',
      'due': '2026-11-19',
      'prompt': 'Define a cell.',
      'answer': 'The basic unit of life.',
    },
    {
      'id': 'today',
      'subject': 's',
      'due': todayDate,
      'prompt': 'Define a tissue.',
      'answer': 'A group of specialised cells.',
    },
    {
      'id': 'future',
      'subject': 's',
      'due': '2026-11-21',
      'prompt': 'Define an organ.',
      'answer': 'A group of tissues.',
    },
  ];

  // --- Due Queue Selection ---
  final due = dueQuestions(questionBank, todayDate);
  check(
    due.map((q) => q['id']).join(',') == 'overdue,today',
    'Daily revision includes today and overdue questions only',
  );

  // --- Practice Plan Modes ---
  check(
    buildPracticePlan(due, 'Written / problem solving').included == 2,
    'Written daily practice includes every due question',
  );
  final blankPlan = buildPracticePlan(due, 'Fill in the blanks');
  check(
    blankPlan.questions.every((q) => q['id'] != 'future') &&
        blankPlan.included == 2,
    'Blank practice cannot pull in future questions',
  );
  final matchingPlan = buildPracticePlan(due, 'Matching');
  final matchingSourceIds = matchingPlan.questions.single['_sourceIds'] as List;
  check(
    matchingSourceIds.toSet().containsAll(['overdue', 'today']) &&
        !matchingSourceIds.contains('future'),
    'Matching rounds use only due source questions',
  );

  // --- Edge Cases & Immutability ---
  check(
    dueQuestions(questionBank.skip(2), todayDate).isEmpty,
    'An empty daily queue cannot fall back to all questions',
  );
  final singleDueMatching = buildPracticePlan(due.take(1).toList(), 'Matching');
  check(
    singleDueMatching.questions.isEmpty && singleDueMatching.message.isNotEmpty,
    'Matching explains when only one due question is available',
  );
  check(
    dueQuestions([
          {'id': 'legacy'},
        ], todayDate).length ==
        1,
    'Older questions without a review date remain available',
  );
  check(
    questionBank.length == 3 && questionBank.last['due'] == '2026-11-21',
    'Preparing daily revision leaves the saved bank unchanged',
  );
}
