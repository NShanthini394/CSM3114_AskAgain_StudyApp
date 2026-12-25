// Standalone checks for subject colour palette migration, persistence, and
// title-case heading formatting.

import 'dart:convert';
import 'dart:io';

import 'package:askagain/data/heading_case.dart';
import 'package:askagain/data/subject_styles.dart';

void main() {
  void check(bool passed, String label) {
    if (!passed) throw StateError(label);
    stdout.writeln('PASS $label');
  }

  // --- Subject Colour Migration & Persistence ---
  final legacySubjects = <SubjectRecord>[
    {'id': 'bio', 'kind': 'subject', 'name': 'Biology'},
    {'id': 'maths', 'kind': 'subject', 'name': 'Mathematics'},
    {'id': 'code', 'kind': 'subject', 'name': 'Dart', 'colourIndex': 3},
  ];
  final migratedStyles = missingSubjectStyles(legacySubjects);
  check(
    migratedStyles.length == 2 &&
        migratedStyles[0]['colourIndex'] == 0 &&
        migratedStyles[1]['colourIndex'] == 1,
    'Upgrade preserves the previous folder colour order',
  );
  check(
    !migratedStyles.any((subject) => subject['id'] == 'code'),
    'Upgrade keeps existing saved colours',
  );
  check(
    !legacySubjects.first.containsKey('colourIndex'),
    'Colour preparation does not mutate input records',
  );

  final storedSubjects = <String, SubjectRecord>{
    for (final row in [...legacySubjects, ...migratedStyles]) row['id']: row,
  };
  final renamedSubject = styledSubjectUpdates(storedSubjects, [
    {'id': 'maths', 'kind': 'subject', 'name': 'Statistics'},
  ]).single;
  check(
    renamedSubject['colourIndex'] == 1,
    'Renaming without a colour field retains the saved colour',
  );

  final remainingSubjects = {...storedSubjects}..remove('bio');
  check(
    subjectColour(remainingSubjects['maths']) == 1,
    'Deleting another subject cannot change an existing colour',
  );
  check(
    missingSubjectStyles(remainingSubjects.values.toList().reversed).isEmpty,
    'Reordering saved subjects does not assign new colours',
  );

  final deserializedSubjects =
      (jsonDecode(jsonEncode(remainingSubjects)) as Map).map(
        (key, value) =>
            MapEntry(key as String, Map<String, dynamic>.from(value)),
      );
  check(
    subjectColour(deserializedSubjects['code']) == 3,
    'Saved colour survives notebook serialization',
  );

  // --- Palette Assignment & Validation ---
  final newSubjects = styledSubjectUpdates(storedSubjects, [
    {'id': 'new1', 'kind': 'subject', 'name': 'History'},
    {'id': 'new2', 'kind': 'subject', 'name': 'Physics'},
  ]);
  check(
    newSubjects[0]['colourIndex'] == 3 && newSubjects[1]['colourIndex'] == 0,
    'Multiple new subjects receive valid cycling palette colours',
  );
  check(
    subjectColour({'colourIndex': 'green'}) == 0 &&
        subjectColour({'colourIndex': -1}) == 0 &&
        subjectColour(null) == 0,
    'Malformed or removed subject colours use a safe fallback',
  );
  final repairedSubjects = missingSubjectStyles([
    {'id': 'bad', 'colourIndex': 99},
  ]);
  check(
    repairedSubjects.single['colourIndex'] == 0,
    'Upgrade repairs out-of-range colours',
  );

  final sampleQuestion = {
    'id': 'q',
    'subject': 'maths',
    'prompt': 'pH of H2O?',
    'answer': 'pH 7',
  };
  final untouchedQuestion = styledSubjectUpdates(storedSubjects, [
    sampleQuestion,
  ]).single;
  check(
    identical(sampleQuestion, untouchedQuestion) &&
        untouchedQuestion['prompt'] == 'pH of H2O?',
    'Subject styling never changes question content or case',
  );

  // --- Heading Case Formatting ---
  check(
    headingCase('revision queue') == 'Revision Queue',
    'Section words use title case',
  );
  check(
    headingCase('revise by subject') == 'Revise by Subject',
    'Short linking words remain lowercase',
  );
  check(
    headingCase('the role of a neuron') == 'The Role of a Neuron',
    'Articles follow heading position',
  );
  check(
    headingCase('Welcome to AskAgain with AI and PDF') ==
        'Welcome to AskAgain with AI and PDF',
    'Brand names and acronyms retain their casing',
  );
  check(
    headingCase('') == '' && headingCase('123') == '123',
    'Empty or numeric headings are safe',
  );
}
