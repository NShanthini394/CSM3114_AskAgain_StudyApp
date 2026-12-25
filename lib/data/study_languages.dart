/// Supported study output languages and AI prompt instructions.
library;

/// Canonical language options presented when generating notes or questions.
const studyLanguages = [
  'Same as uploaded notes',
  'English',
  'Bahasa Melayu',
  'Tamil',
  'Simplified Chinese',
];

/// Normalises legacy or blank language labels to their canonical display name.
String normaliseStudyLanguage(String? value) => switch (value?.trim()) {
  null || '' || 'Same as notes' => studyLanguages.first,
  'Malay' => 'Bahasa Melayu',
  'Chinese' => 'Simplified Chinese',
  final String language => language,
};

/// Returns all standard languages plus any custom [saved] language without duplicates.
List<String> availableStudyLanguages(String? saved) =>
    {...studyLanguages, normaliseStudyLanguage(saved)}.toList();

/// Builds the language guidance injected into AI generation prompts.
String generationLanguageInstruction(String? selected) {
  final language = normaliseStudyLanguage(selected);
  if (language == studyLanguages.first) {
    return 'Write each question and its answer in the language of its supporting source passage. For multilingual notes, follow the language of each passage. Preserve technical terms, formulas and code. Do not translate the evidence.';
  }
  return 'Write both questions and answers in $language. Preserve the source meaning, technical terms, formulas and code. Keep evidence quoted exactly in its original source language.';
}
