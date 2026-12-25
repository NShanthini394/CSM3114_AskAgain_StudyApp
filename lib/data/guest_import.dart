/// Rules for merging local or anonymous guest records into a signed-in account.
library;

/// Returns guest records from [source] that can be safely imported into
/// [destination] without overwriting existing data or conflicting documents.
List<Map<String, dynamic>> guestRecordsToImport(
  Map<String, dynamic> source,
  Map<String, dynamic> destination,
) {
  final sourceMaps = source.values.whereType<Map>();

  // Identify documents already present in destination so their child questions
  // and attempts are not duplicated or mismatched.
  final conflictingDocuments = sourceMaps
      .where(
        (record) =>
            record['kind'] == 'document' &&
            destination.containsKey(record['id']),
      )
      .map((record) => record['id'])
      .toSet();

  final conflictingQuestions = sourceMaps
      .where(
        (record) =>
            record['kind'] == 'question' &&
            conflictingDocuments.contains(record['document']),
      )
      .map((record) => record['id'])
      .toSet();

  return sourceMaps
      .where((record) {
        final id = record['id'];
        if (id is! String || destination.containsKey(id)) return false;

        // Skip transient lock and daily quota records.
        if (id == 'generation-lock' || id.startsWith('usage-')) return false;

        // Skip records tied to conflicting documents or questions.
        if (conflictingDocuments.contains(record['document'])) return false;
        if (conflictingQuestions.contains(record['question'])) return false;
        if (record['questionIds'] is List &&
            (record['questionIds'] as List).any(
              conflictingQuestions.contains,
            )) {
          return false;
        }
        return true;
      })
      .map((record) => Map<String, dynamic>.from(record))
      .toList();
}

/// Whether an anonymous guest session should be linked directly to the incoming
/// credential rather than performing a fresh sign-in.
bool shouldLinkGuestCredential({
  required bool anonymous,
  required bool registering,
  required String provider,
}) => anonymous && (registering || provider != 'password');
