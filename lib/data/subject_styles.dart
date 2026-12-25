/// Subject folder colour assignment and backwards-compatible style migration.
library;

typedef SubjectRecord = Map<String, dynamic>;

const _subjectColourCount = 4;

/// Whether [value] is a valid subject folder colour index (`0..3`).
bool validSubjectColour(dynamic value) =>
    value is int && value >= 0 && value < _subjectColourCount;

/// Returns the saved colour index for [subject], defaulting to `0`.
int subjectColour(SubjectRecord? subject) =>
    validSubjectColour(subject?['colourIndex'])
    ? subject!['colourIndex'] as int
    : 0;

/// Produces update records for any existing subjects missing a valid colour index.
List<SubjectRecord> missingSubjectStyles(Iterable<SubjectRecord> subjects) => [
  for (final item in subjects.indexed)
    if (!validSubjectColour(item.$2['colourIndex']))
      {...item.$2, 'colourIndex': item.$1 % _subjectColourCount},
];

/// Ensures every subject record in [updates] carries a valid `colourIndex`,
/// preserving existing colours or cycling through the 4-colour palette for new ones.
List<SubjectRecord> styledSubjectUpdates(
  Map<String, SubjectRecord> stored,
  List<SubjectRecord> updates,
) {
  var nextIndex = stored.values.where((row) => row['kind'] == 'subject').length;
  final assignedById = <String, int>{};

  return [
    for (final row in updates)
      if (row['kind'] != 'subject')
        row
      else
        {
          ...row,
          'colourIndex': validSubjectColour(row['colourIndex'])
              ? row['colourIndex']
              : assignedById.putIfAbsent(row['id'] as String, () {
                  final previous = stored[row['id']];
                  return validSubjectColour(previous?['colourIndex'])
                      ? subjectColour(previous)
                      : nextIndex++ % _subjectColourCount;
                }),
        },
  ];
}
