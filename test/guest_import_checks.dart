// Standalone checks for guest-to-account record import rules and credential
// linking behavior.

import 'dart:io';

import 'package:askagain/data/guest_import.dart';

void main() {
  void check(bool passed, String label) {
    if (!passed) throw StateError(label);
    stdout.writeln('PASS $label');
  }

  // --- Record Transfer & Deduplication ---
  final guestSource = <String, dynamic>{
    'profile': {'id': 'profile', 'name': 'Guest'},
    'q': {'id': 'q', 'kind': 'question', 'prompt': 'A new question'},
    'guest-trial': {'id': 'guest-trial', 'kind': 'trial'},
    'generation-lock': {'id': 'generation-lock'},
    'usage-20261119': {'id': 'usage-20261119'},
  };
  final existingTarget = <String, dynamic>{
    'profile': {'id': 'profile', 'name': 'Existing user'},
  };

  final importedRecords = guestRecordsToImport(guestSource, existingTarget);
  check(
    importedRecords.any((record) => record['id'] == 'q') &&
        !importedRecords.any((record) => record['id'] == 'profile'),
    'Guest questions transfer while the existing account profile is retained',
  );
  check(
    !importedRecords.any(
      (record) =>
          record['id'] == 'generation-lock' || record['id'] == 'usage-20261119',
    ),
    'Temporary locks and source daily counters are excluded',
  );
  check(
    importedRecords.any((record) => record['id'] == 'guest-trial'),
    'Trial receipt survives conversion',
  );

  final mergedTarget = <String, dynamic>{
    ...existingTarget,
    for (final record in importedRecords) record['id'] as String: record,
  };
  check(
    guestRecordsToImport(guestSource, mergedTarget).isEmpty,
    'Retrying an import does not duplicate existing records',
  );

  // --- Conflict Protection ---
  final duplicateSource = <String, dynamic>{
    'd': {'id': 'd', 'kind': 'document'},
    'dq': {'id': 'dq', 'kind': 'question', 'document': 'd'},
    'a': {'id': 'a', 'kind': 'attempt', 'question': 'dq'},
  };
  check(
    guestRecordsToImport(duplicateSource, {
      'd': {'id': 'd'},
    }).isEmpty,
    'Duplicate source documents cannot attach guest history to unrelated target questions',
  );
  check(
    !guestRecordsToImport(
      {
        ...duplicateSource,
        'round': {
          'id': 'round',
          'kind': 'attempt',
          'question': 'another-question',
          'questionIds': ['another-question', 'dq'],
        },
      },
      {
        'd': {'id': 'd'},
      },
    ).any((record) => record['id'] == 'round'),
    'Matching history cannot attach conflicting secondary source questions',
  );

  // --- Credential Linking Rules ---
  check(
    !shouldLinkGuestCredential(
      anonymous: true,
      registering: false,
      provider: 'password',
    ),
    'Email sign-in never silently creates an account',
  );
  check(
    shouldLinkGuestCredential(
      anonymous: true,
      registering: true,
      provider: 'password',
    ),
    'Email registration upgrades the anonymous identity',
  );
  check(
    shouldLinkGuestCredential(
      anonymous: true,
      registering: false,
      provider: 'google.com',
    ),
    'Google sign-in can upgrade the anonymous identity',
  );
}
