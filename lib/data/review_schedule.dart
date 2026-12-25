/// Spaced-repetition review scheduling for practice and recall activities.
library;

import 'study_rules.dart';

/// Computes the updated review schedule fields for [source] after a review
/// with [rating] at timestamp [now].
///
/// For `recall` sessions, three distinct days of successful recall promote
/// the item to mastered (`rating == 3`). Same-day repeat successes preserve
/// the existing interval so multiple reviews in one day do not over-inflate it.
Map<String, dynamic> scheduledReview(
  Map<String, dynamic> source,
  int rating,
  DateTime now, {
  String activity = 'practice',
}) {
  final localNow = now.toLocal();
  final todayKey = localNow.toIso8601String().split('T').first;
  final previousDays = List<String>.from(source['recallSuccessDays'] ?? []);

  var effectiveRating = rating;
  var recallDays = previousDays;

  if (rating < 2) {
    recallDays = [];
  } else if (activity == 'recall') {
    recallDays = {...previousDays, todayKey}.toList()..sort();
    if (recallDays.length >= 3 || source['rating'] == 3) {
      effectiveRating = 3;
    }
  }

  final previousInterval = source['interval'] as int? ?? 0;
  final isSameDayRepeat =
      effectiveRating >= 2 &&
      source['reviewedOn'] == todayKey &&
      previousInterval > 0 &&
      (source['rating'] as int? ?? 0) >= 2;

  final interval = isSameDayRepeat
      ? previousInterval
      : nextInterval(previousInterval, effectiveRating);
  final dueDate = DateTime(
    localNow.year,
    localNow.month,
    localNow.day + interval,
  );

  return {
    ...source,
    'rating': effectiveRating,
    'interval': interval,
    'reviewedOn': todayKey,
    'recallSuccessDays': recallDays,
    'due': dueDate.toIso8601String().split('T').first,
  };
}
