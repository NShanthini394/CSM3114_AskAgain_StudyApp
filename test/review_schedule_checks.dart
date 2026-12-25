// Standalone checks for spaced-repetition review scheduling and recall mastery.

import 'dart:io';

import 'package:askagain/data/review_schedule.dart';

void main() {
  var passedCount = 0;
  void check(bool passed, String label) {
    if (!passed) throw StateError(label);
    passedCount++;
    stdout.writeln('PASS $label');
  }

  final sourceQuestion = <String, dynamic>{
    'id': 'q',
    'prompt': 'Original question',
    'answer': 'Original answer',
    'chapter': 'c1',
  };

  // --- Recall Mastery Progression ---
  final firstReview = scheduledReview(
    sourceQuestion,
    2,
    DateTime(2026, 11, 19),
    activity: 'recall',
  );
  check(
    firstReview['rating'] == 2,
    'One fully remembered card becomes understood',
  );

  final sameDayRepeat = scheduledReview(
    firstReview,
    2,
    DateTime(2026, 11, 19, 20),
    activity: 'recall',
  );
  check(
    (sameDayRepeat['recallSuccessDays'] as List).length == 1 &&
        sameDayRepeat['rating'] == 2,
    'Same-day repetitions cannot inflate mastery',
  );

  final secondReview = scheduledReview(
    firstReview,
    2,
    DateTime(2026, 11, 23),
    activity: 'recall',
  );
  final thirdReview = scheduledReview(
    secondReview,
    2,
    DateTime(2026, 12, 1),
    activity: 'recall',
  );
  check(
    thirdReview['rating'] == 3,
    'Fully remembered reviews on three separate dates earn mastery',
  );

  // --- Reset, Preservation & Practice Ratings ---
  final forgottenReview = scheduledReview(
    thirdReview,
    0,
    DateTime(2026, 12, 10),
    activity: 'recall',
  );
  check(
    forgottenReview['rating'] == 0 &&
        (forgottenReview['recallSuccessDays'] as List).isEmpty &&
        forgottenReview['interval'] == 1,
    'Forgotten recall resets the success history and schedules tomorrow',
  );
  check(
    thirdReview['prompt'] == sourceQuestion['prompt'] &&
        thirdReview['answer'] == sourceQuestion['answer'] &&
        thirdReview['chapter'] == 'c1',
    'Scheduling preserves question content and chapter',
  );
  check(
    scheduledReview(thirdReview, 3, DateTime(2026, 12, 10))['rating'] == 3,
    'Existing practice mastery ratings remain supported',
  );

  stdout.writeln('$passedCount review-schedule checks passed.');
}
