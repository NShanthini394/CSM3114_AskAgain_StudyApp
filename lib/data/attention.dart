/// Groups questions that need extra attention based on recent practice attempts.
library;

import 'study_content.dart';

/// A collection of questions sharing the same attention [reason] (mistake or low rating).
class AttentionGroup {
  const AttentionGroup(this.reason, this.questions);

  final String reason;
  final List<ContentRecord> questions;
}

/// Extracts the non-empty question IDs referenced by an [attempt] record.
List<String> attemptedQuestionIds(ContentRecord attempt) {
  final stored = attempt['questionIds'];
  final ids = stored is List
      ? stored.whereType<String>().where((id) => id.isNotEmpty).toSet()
      : <String>{};

  if (ids.isEmpty && attempt['question'] is String) {
    final singleId = attempt['question'] as String;
    if (singleId.isNotEmpty) ids.add(singleId);
  }
  return ids.toList();
}

/// Parses an attempt's timestamp, falling back to its date or Unix epoch.
DateTime _attemptTime(ContentRecord attempt) =>
    DateTime.tryParse(attempt['timestamp']?.toString() ?? '') ??
    DateTime.tryParse(attempt['date']?.toString() ?? '') ??
    DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

/// Builds the latest non-recall attempt for each question ID.
Map<String, ContentRecord> _latestPracticeAttempts(
  Iterable<ContentRecord> attempts,
) {
  final latestByQuestion = <String, ContentRecord>{};
  for (final attempt in attempts) {
    // Recall sessions do not record a mistake reason and must not erase one.
    if (attempt['activity'] == 'recall') continue;

    for (final questionId in attemptedQuestionIds(attempt)) {
      final previous = latestByQuestion[questionId];
      if (previous == null ||
          !_attemptTime(attempt).isBefore(_attemptTime(previous))) {
        latestByQuestion[questionId] = attempt;
      }
    }
  }
  return latestByQuestion;
}

/// Determines the attention label for a question's latest [attempt], or `''`
/// if it does not require attention.
String _attentionReason(ContentRecord? attempt) {
  final recordedReason = (attempt?['mistake'] as String? ?? '').trim();
  if (recordedReason.isNotEmpty) return recordedReason;

  final rating = attempt?['rating'];
  if (rating == 0) return 'Forgot';
  if (rating == 1) return 'Partially remembered';
  return '';
}

/// Groups approved questions that need attention by their latest practice issue.
///
/// One entry per current question is included, using its latest practice attempt.
/// Recall sessions do not record a difficulty and must not erase one.
List<AttentionGroup> attentionGroups(
  Iterable<ContentRecord> questions,
  Iterable<ContentRecord> attempts,
) {
  final latestAttempts = _latestPracticeAttempts(attempts);
  final grouped = <String, Map<String, ContentRecord>>{};

  for (final question in questions) {
    if (question['approved'] == false) continue;
    final id = question['id']?.toString() ?? '';
    if (id.isEmpty) continue;

    final attempt = latestAttempts[id];
    final rating = attempt?['rating'];
    // Skip mastered questions (rating == 3).
    if (rating == 3 || question['rating'] == 3) continue;

    final reason = _attentionReason(attempt);
    if (reason.isNotEmpty) {
      (grouped[reason] ??= {})[id] = question;
    }
  }

  final result = [
    for (final entry in grouped.entries)
      AttentionGroup(
        entry.key,
        entry.value.values.toList()..sort(
          (a, b) => (a['studyPrompt'] ?? a['prompt']).toString().compareTo(
            (b['studyPrompt'] ?? b['prompt']).toString(),
          ),
        ),
      ),
  ];

  // Order groups by size descending, then alphabetically by reason.
  result.sort((a, b) {
    final sizeComparison = b.questions.length.compareTo(a.questions.length);
    return sizeComparison == 0 ? a.reason.compareTo(b.reason) : sizeComparison;
  });
  return result;
}
