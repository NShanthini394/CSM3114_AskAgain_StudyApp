/// Core spaced-repetition intervals, AI generation quotas, and numeric grading rules.
library;

import 'dart:math' as math;

// --- Spaced Repetition ---

/// Computes the next review interval (in days) from the [previous] interval
/// and self-assessed [rating] (`0` = forgot, `1` = partial, `2` = good, `3` = mastered).
int nextInterval(int previous, int rating) => switch (rating) {
  0 => 1,
  1 => 2,
  2 => (previous * 2).clamp(4, 90),
  3 => (previous * 3).clamp(10, 180),
  _ => throw ArgumentError.value(rating, 'rating'),
};

// --- AI Generation Limits & Quotas ---

/// Maximum AI generation requests allowed per account per UTC day.
const dailyGenerationRequestAllowance = 16;

/// Caps how many questions can be generated for the selected [pages] based on
/// both total character length and page count.
int questionLimit(Map<int, String> pages) {
  if (pages.isEmpty) return 0;
  final totalCharacters = pages.values.fold(
    0,
    (total, page) => total + page.length,
  );
  final pageBound = pages.length == 1
      ? math.max(3, (totalCharacters / 180).ceil())
      : pages.length * 3;
  final characterBound = math.max(1, (totalCharacters / 65).ceil());
  return math.min(100, math.min(characterBound, pageBound));
}

/// Estimates how many AI requests are needed to generate [questions] from [pages].
int estimatedGenerationRequests(int pages, int questions) {
  if (pages <= 0 || questions <= 0) return 0;
  return math.min(
    questions,
    math.max((pages / 6).ceil(), (questions / 8).ceil()),
  );
}

/// Checks whether a proposed generation request fits within per-request bounds
/// and the account's daily request allowance.
bool withinDailyGenerationAllowance({
  required int usedRequests,
  required int requestedRequests,
  required int requestedPages,
  required int requestedQuestions,
}) {
  return usedRequests >= 0 &&
      requestedRequests >= 0 &&
      requestedPages > 0 &&
      requestedPages <= 80 &&
      requestedQuestions > 0 &&
      requestedQuestions <= 100 &&
      usedRequests + requestedRequests <= dailyGenerationRequestAllowance;
}

// --- Numerical Answer Checking ---

/// Returns `true` when [submitted] parses to a finite number within [tolerance]
/// of [expected] and its trimmed unit matches [expectedUnit].
bool matchesNumericAnswer(
  String submitted,
  double expected,
  double tolerance,
  String submittedUnit,
  String expectedUnit,
) {
  final actual = double.tryParse(submitted.trim());
  return actual != null &&
      actual.isFinite &&
      tolerance >= 0 &&
      (actual - expected).abs() <= tolerance + 1e-12 &&
      submittedUnit.trim() == expectedUnit.trim();
}
