/// Title-case formatting for app-owned English headings.
library;

/// Minor English words kept lowercase unless they start or end a heading.
const _minorWords = {
  'a',
  'an',
  'and',
  'as',
  'at',
  'but',
  'by',
  'for',
  'from',
  'in',
  'into',
  'nor',
  'of',
  'on',
  'or',
  'the',
  'to',
  'up',
  'via',
  'with',
};

final _wordPattern = RegExp(r"[A-Za-z]+(?:['’][A-Za-z]+)*");

/// Formats app-owned English headings in title case.
///
/// Intended for UI headings only — never apply to user-created educational content.
String headingCase(String text) {
  final words = _wordPattern.allMatches(text).toList();
  var wordIndex = 0;

  return text.replaceAllMapped(_wordPattern, (match) {
    final word = match.group(0)!;
    final currentIndex = wordIndex++;

    if (currentIndex > 0 &&
        currentIndex < words.length - 1 &&
        _minorWords.contains(word.toLowerCase())) {
      return word.toLowerCase();
    }

    // Preserve acronyms and camel-cased brand names (e.g. PDF, AI, AskAgain).
    if (word == word.toUpperCase() ||
        word.substring(1).contains(RegExp('[A-Z]'))) {
      return word;
    }

    return word[0].toUpperCase() + word.substring(1).toLowerCase();
  });
}
