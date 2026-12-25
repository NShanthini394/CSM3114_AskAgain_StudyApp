/// Central application state store for AskAgain (cloud Firestore or local storage).
library;

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/account_auth.dart';
import '../services/note_image_store.dart';
import 'appearance.dart';
import 'guest_import.dart';
import 'review_schedule.dart';
import 'study_content.dart' show dueQuestions;
import 'subject_styles.dart';
import 'visual_summary.dart';

// --- Shared Types & Top-Level Helpers ---

typedef StudyRecord = Map<String, dynamic>;

/// Available AI explanation depth levels configurable in the user profile.
const explanationDepths = ['Quick review', 'Balanced', 'In-depth'];

/// Default explanation depth for new profiles.
const defaultExplanationDepth = 'Balanced';

/// Resolves the learner's explanation depth, migrating legacy `level` values
/// when `explanationDepth` has not yet been saved.
String profileExplanationDepth(StudyRecord profile) {
  final saved = profile['explanationDepth']?.toString();
  if (explanationDepths.contains(saved)) return saved!;
  return switch (profile['level']?.toString()) {
    'Pre-university' => 'In-depth',
    'Postgraduate' || 'Professional' => 'In-depth',
    _ => defaultExplanationDepth,
  };
}

/// Returns the AI prompt guidance corresponding to the profile's explanation depth.
String explanationDepthInstruction(StudyRecord profile) =>
    switch (profileExplanationDepth(profile)) {
      'Quick review' => 'Keep only the core takeaway for fast recall: use 2 to 3 brief bullet points (about 25 to 50 words total), focusing on essential definitions, key terms, or formulas.',
      'In-depth' => 'Give thorough, exam-ready detail: use 4 to 6 structured bullet points (about 90 to 150 words total), covering definitions, step-by-step reasoning, equations/units, contrasts, and concrete examples from the source.',
      _ => 'Give clear, practical study detail: use 3 to 4 concise bullet points (about 50 to 90 words total), explaining the main idea, how or why it works, and key terms, formulas, or examples.',
    };

/// Formats [t] (or the current local time) as an ISO-8601 date string (`YYYY-MM-DD`).
String today([DateTime? t]) {
  final date = t == null
      ? DateTime.now().toLocal()
      : (t.isUtc ? t : t.toLocal());
  return date.toIso8601String().split('T').first;
}

int _idSequence = 0;

/// Generates a locally unique record ID combining microsecond time and a counter.
String newId() => '${DateTime.now().microsecondsSinceEpoch}-${_idSequence++}';

// --- Notebook Store ---

/// Observable repository holding all user study records, preferences, and auth state.
///
/// Persists to Firestore when Firebase is configured (`cloud == true`), or to
/// `SharedPreferences` for offline/local guest builds.
class Notebook extends ChangeNotifier {
  Notebook._(this.prefs, this.cloud);

  static const _firestoreBatchLimit = 400;

  final SharedPreferences prefs;
  final bool cloud;

  bool active = false;
  Map<String, StudyRecord> records = {};

  // --- Bootstrap ---

  /// Initializes Firebase (when configured), loads preferences, and restores
  /// any active user or local guest session.
  static Future<Notebook> open() async {
    const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
    final configured =
        apiKey.isNotEmpty ||
        await const MethodChannel('askagain/config')
                .invokeMethod<bool>('configured') ==
            true;

    if (apiKey.isNotEmpty) {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: apiKey,
          appId: String.fromEnvironment('FIREBASE_APP_ID'),
          messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID'),
          projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
        ),
      );
    }
    if (configured && apiKey.isEmpty) {
      await Firebase.initializeApp();
    }
    if (configured) {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
      );
    }

    final notebook = Notebook._(
      await SharedPreferences.getInstance(),
      configured,
    );
    final hasCloudSession =
        notebook.cloud && FirebaseAuth.instance.currentUser != null;
    final hasLocalSession =
        !notebook.cloud &&
        notebook.prefs.getBool('localOpen') == true &&
        notebook.prefs.getBool('guestChosen') == true;

    if (hasCloudSession || hasLocalSession) {
      await notebook.load();
    }
    return notebook;
  }

  // --- Session & Account Status ---

  bool get guest =>
      !cloud || FirebaseAuth.instance.currentUser?.isAnonymous == true;

  bool get profileComplete => profile['onboarded'] == true;

  bool get tutorialComplete => prefs.getBool('tutorialComplete') == true;

  bool get guestTrialUsed => records.containsKey('guest-trial');

  bool get passwordAccount =>
      cloud &&
      (FirebaseAuth.instance.currentUser?.providerData.any(
            (provider) => provider.providerId == 'password',
          ) ??
          false);

  Future<void> completeTutorial() async {
    await prefs.setBool('tutorialComplete', true);
    notifyListeners();
  }

  // --- Appearance Preferences ---

  ThemeMode get theme {
    final saved = prefs.getString('theme') ?? 'system';
    for (final mode in ThemeMode.values) {
      if (mode.name == saved) return mode;
    }
    return ThemeMode.system;
  }

  Future<void> setTheme(ThemeMode mode) async {
    await prefs.setString('theme', mode.name);
    notifyListeners();
  }

  bool get colorFriendlyPalette =>
      prefs.getBool('colorFriendlyPalette') ?? false;

  Future<void> setColorFriendlyPalette(bool enabled) async {
    await prefs.setBool('colorFriendlyPalette', enabled);
    notifyListeners();
  }

  String get fontFamily => savedFontFamily(prefs.getString('fontFamily'));

  String get textSize => savedTextSize(prefs.getString('textSize'));

  double get textScale => studyTextScale(textSize);

  Future<void> setFontFamily(String family) async {
    await prefs.setString('fontFamily', savedFontFamily(family));
    notifyListeners();
  }

  Future<void> setTextSize(String size) async {
    await prefs.setString('textSize', savedTextSize(size));
    notifyListeners();
  }

  // --- Record Access & Persistence ---

  /// Firestore collection reference for the currently signed-in user.
  CollectionReference<StudyRecord> get collection => FirebaseFirestore.instance
      .collection('users')
      .doc(FirebaseAuth.instance.currentUser!.uid)
      .collection('records');

  /// Returns all stored records matching [kind] (e.g. `'subject'`, `'question'`).
  List<StudyRecord> rows(String kind) =>
      records.values.where((entry) => entry['kind'] == kind).toList();

  /// The user's profile record, or an empty map if not yet created.
  StudyRecord get profile => records['profile'] ?? {};

  /// Loads all records from Firestore or local storage and runs one-time migrations.
  Future<void> load({bool notify = true}) async {
    if (cloud) {
      final snapshot = await collection.get();
      records = {for (final doc in snapshot.docs) doc.id: doc.data()};
    } else {
      final raw = jsonDecode(prefs.getString('notebook') ?? '{}') as Map;
      records = raw.map(
        (key, value) => MapEntry(key as String, StudyRecord.from(value as Map)),
      );
      await prefs.setBool('localOpen', true);
    }

    active = true;
    if (cloud) await _resumeGuestImport();

    // Migrate legacy `level` field to `explanationDepth`.
    if (profile.isNotEmpty && profile['explanationDepth'] == null) {
      final migrated = {
        ...profile,
        'explanationDepth': profileExplanationDepth(profile),
      }..remove('level');
      await save(migrated);
    }

    // Ensure every subject has a persistent folder colour index.
    final missingStyles = missingSubjectStyles(rows('subject'));
    if (missingStyles.isNotEmpty) {
      await change(missingStyles, []);
    }

    if (notify) notifyListeners();
  }

  /// Saves a single record [row].
  Future<void> save(StudyRecord row) => change([row], []);

  /// Applies [updates] and [deletes] atomically in batched writes and notifies listeners.
  Future<void> change(List<StudyRecord> updates, List<String> deletes) async {
    final styledUpdates = styledSubjectUpdates(records, updates);

    if (cloud) {
      final operations = <void Function(WriteBatch)>[
        for (final id in deletes) (batch) => batch.delete(collection.doc(id)),
        for (final row in styledUpdates)
          (batch) => batch.set(collection.doc(row['id']), row),
      ];
      for (
        var start = 0;
        start < operations.length;
        start += _firestoreBatchLimit
      ) {
        final batch = FirebaseFirestore.instance.batch();
        for (final apply in operations.skip(start).take(_firestoreBatchLimit)) {
          apply(batch);
        }
        await batch.commit();
      }
    }

    for (final id in deletes) {
      records.remove(id);
    }
    for (final row in styledUpdates) {
      records[row['id']] = row;
    }

    if (!cloud) {
      await prefs.setString('notebook', jsonEncode(records));
    }
    notifyListeners();
  }

  // --- Authentication & Guest Import ---

  /// Throws a descriptive error if cloud Firebase services are unavailable.
  void requireCloud() {
    if (!cloud) {
      throw StateError(
        'Account services will be available after Firebase is connected. Use Try as guest to explore.',
      );
    }
  }

  /// Starts an anonymous cloud guest session or local offline guest session.
  Future<void> startGuest() async {
    if (cloud && FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
    await load(notify: false);
    if (!cloud) await prefs.setBool('guestChosen', true);

    // Import any pre-existing offline local notebook into the cloud guest session.
    if (cloud && guest && prefs.getString('notebook') != null) {
      final local = jsonDecode(prefs.getString('notebook')!) as Map;
      final imported = guestRecordsToImport(
        Map<String, dynamic>.from(local),
        records,
      );
      if (imported.isNotEmpty) await change(imported, []);
      await prefs.remove('notebook');
      await prefs.setBool('localOpen', false);
    }

    if (profile.isEmpty) {
      await save({
        'id': 'profile',
        'kind': 'profile',
        'name': '',
        'explanationDepth': defaultExplanationDepth,
        'language': 'English',
      });
    }
    notifyListeners();
  }

  /// Completes initial profile onboarding with the learner's [name] and [explanationDepth].
  Future<void> finishProfile(String name, String explanationDepth) async {
    await save({
      ...profile,
      'id': 'profile',
      'kind': 'profile',
      'name': name,
      'explanationDepth': explanationDepth,
      'onboarded': true,
    });
  }

  /// Signs in with Google, linking the current guest session when eligible.
  Future<void> googleLogin() async {
    requireCloud();
    await _acceptCredential(await AccountAuth.googleCredential());
    final displayName = FirebaseAuth.instance.currentUser!.displayName;
    if (displayName != null && (profile['name'] ?? '').toString().isEmpty) {
      await save({...profile, 'name': displayName});
    }
  }

  /// Signs in or registers with email and password.
  Future<void> login(
    String email,
    String password, {
    bool register = false,
    String name = '',
    String explanationDepth = '',
    String language = '',
  }) async {
    requireCloud();
    await _acceptCredential(
      EmailAuthProvider.credential(email: email, password: password),
      register: register,
    );
  }

  /// Permanently deletes the user's cloud data, images, and auth account.
  Future<void> deleteAccount(String? password) async {
    if (cloud) {
      await AccountAuth.reauthenticate(password);
      final uid = FirebaseAuth.instance.currentUser!.uid;
      await NoteImageStore.deleteAllForUser(uid);

      // Read the authoritative cloud snapshot, including records created on another phone.
      final snapshot = await collection.get();
      final deletable = snapshot.docs
          .where(
            (doc) => doc.id != 'guest-trial' && !doc.id.startsWith('usage-'),
          )
          .toList();

      for (var i = 0; i < deletable.length; i += _firestoreBatchLimit) {
        final batch = FirebaseFirestore.instance.batch();
        for (final doc in deletable.skip(i).take(_firestoreBatchLimit)) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }

      await FirebaseFirestore.instance.collection('users').doc(uid).delete();
      await FirebaseAuth.instance.currentUser!.delete();
    }

    await prefs.remove('notebook');
    await prefs.remove('pendingGuestImport');
    await prefs.setBool('localOpen', false);
    records = {};
    active = false;
    notifyListeners();
  }

  /// Signs out of the current session and clears in-memory records.
  Future<void> logout() async {
    if (cloud) await FirebaseAuth.instance.signOut();
    await prefs.remove('pendingGuestImport');
    await prefs.setBool('localOpen', false);
    active = false;
    records = {};
    notifyListeners();
  }

  /// Snapshots guest records before an auth transition so they can be merged
  /// into the destination account after sign-in completes.
  Future<void> _rememberGuest() async {
    if (!active && cloud && prefs.getString('notebook') != null) {
      await prefs.setString(
        'pendingGuestImport',
        jsonEncode({
          'source': 'local',
          'records': jsonDecode(prefs.getString('notebook')!),
        }),
      );
      return;
    }
    if (!active || !guest) return;

    await prefs.setString(
      'pendingGuestImport',
      jsonEncode({
        'source': cloud ? FirebaseAuth.instance.currentUser!.uid : 'local',
        'records': records,
      }),
    );
  }

  /// Imports any pending guest snapshot into the signed-in account once.
  Future<void> _resumeGuestImport() async {
    if (guest) return;
    final saved = prefs.getString('pendingGuestImport');
    if (saved == null) return;

    final data = jsonDecode(saved) as Map;
    final source = data['source'] as String;
    final marker = 'import-$source';

    if (!records.containsKey(marker)) {
      final imported = guestRecordsToImport(
        Map<String, dynamic>.from(data['records']),
        records,
      );
      await change([
        ...imported,
        {'id': marker, 'kind': 'importReceipt'},
      ], []);
    }

    await prefs.remove('pendingGuestImport');
    if (source == 'local') {
      await prefs.remove('notebook');
      await prefs.setBool('localOpen', false);
    }
  }

  /// Authenticates with [credential], linking an anonymous guest user when appropriate.
  Future<void> _acceptCredential(
    AuthCredential credential, {
    bool register = false,
  }) async {
    final auth = FirebaseAuth.instance;
    await _rememberGuest();
    final currentUser = auth.currentUser;

    try {
      if (shouldLinkGuestCredential(
        anonymous: currentUser?.isAnonymous == true,
        registering: register,
        provider: credential.providerId,
      )) {
        try {
          await currentUser!.linkWithCredential(credential);
        } on FirebaseAuthException catch (e) {
          final alreadyInUse = const [
            'credential-already-in-use',
            'email-already-in-use',
          ].contains(e.code);
          if (!alreadyInUse || register) rethrow;
          await auth.signInWithCredential(credential);
        }
      } else if (register && credential is EmailAuthCredential) {
        await auth.createUserWithEmailAndPassword(
          email: credential.email,
          password: credential.password!,
        );
      } else {
        await auth.signInWithCredential(credential);
      }
    } catch (_) {
      await prefs.remove('pendingGuestImport');
      rethrow;
    }

    await load(notify: false);
    if (profile.isEmpty) {
      await save({
        'id': 'profile',
        'kind': 'profile',
        'name': auth.currentUser!.displayName ?? '',
        'explanationDepth': defaultExplanationDepth,
        'language': 'English',
      });
    }
    notifyListeners();
  }

  // --- Questions, Note-Derived Cards & Spaced-Repetition Rating ---

  /// Returns all approved saved questions plus reviewable questions derived
  /// from visual/study notes.
  List<StudyRecord> get questions {
    final saved = rows('question')
        .where((question) => question['approved'] == true)
        .toList();
    final noteQuestions = <StudyRecord>[];
    final notes = [...rows('studyNote'), ...rows('visualSummary')];

    for (final note in notes) {
      noteQuestions.addAll(_deriveQuestionsFromNote(note));
    }
    return [...saved, ...noteQuestions];
  }

  /// Returns IDs of all review questions derived from a specific [noteId].
  List<String> noteQuestionIds(String noteId) => questions
      .where(
        (question) =>
            question['_noteDerived'] == true && question['noteId'] == noteId,
      )
      .map((question) => question['id'] as String)
      .toList();

  /// Returns all questions currently due for review today.
  List<StudyRecord> get due => dueQuestions(questions, today());

  /// Extracts reviewable study question records from a single [note].
  List<StudyRecord> _deriveQuestionsFromNote(StudyRecord note) {
    final noteId = note['id']?.toString() ?? '';
    if (noteId.isEmpty) return const [];

    final reviews = note['reviews'] is Map
        ? Map<String, dynamic>.from(note['reviews'] as Map)
        : <String, dynamic>{};
    final points = _extractNotePoints(note['nodes'] as List? ?? const []);
    if (points.isEmpty) return const [];

    if (note['style'] == 'Compare') {
      return [_buildComparisonNoteQuestion(note, noteId, points, reviews)];
    }
    return [
      for (var index = 0; index < points.length; index++)
        _buildPointNoteQuestion(note, noteId, points[index], index, reviews),
    ];
  }

  List<VisualSummaryNode> _extractNotePoints(List<dynamic> rawNodes) {
    final points = <VisualSummaryNode>[];
    for (var index = 0; index < rawNodes.length; index++) {
      final raw = rawNodes[index];
      if (raw is! Map) continue;
      final point = VisualSummaryNode.fromMap(raw);
      if (point.label.trim().isEmpty || point.detail.trim().isEmpty) continue;
      points.add(
        VisualSummaryNode(
          id: point.id.isEmpty ? 'point-$index' : point.id,
          label: point.label,
          frontQuestion: point.frontQuestion,
          detail: point.detail,
          sourcePage: point.sourcePage,
          evidence: point.evidence,
          group: point.group,
          imagePath: point.imagePath,
          imageData: point.imageData,
        ),
      );
    }
    return points;
  }

  StudyRecord _buildComparisonNoteQuestion(
    StudyRecord note,
    String noteId,
    List<VisualSummaryNode> points,
    Map<String, dynamic> reviews,
  ) {
    final sides = points
        .map(
          (point) => point.group.trim().isEmpty ? 'Idea' : point.group.trim(),
        )
        .toSet()
        .toList();
    final rowsByFeature = <String, Map<String, String>>{};

    for (final point in points) {
      final row = rowsByFeature.putIfAbsent(point.label, () => {});
      final side = point.group.trim().isEmpty ? 'Idea' : point.group.trim();
      row[side] = row.containsKey(side)
          ? '${row[side]}; ${point.detail}'
          : point.detail;
    }

    final comparisonRows = [
      for (final entry in rowsByFeature.entries)
        {'feature': entry.key, 'values': entry.value},
    ];
    final values = sides.isEmpty ? ['Idea'] : sides;
    final answer = rowsByFeature.entries
        .map(
          (entry) =>
              '${entry.key}\n${values.map((side) => '$side: ${entry.value[side] ?? '—'}').join('\n')}',
        )
        .join('\n\n');

    final prompt = sides.length >= 2
        ? 'How do ${sides.join(' and ')} compare across these features?'
        : points.first.frontQuestion.trim().isEmpty
        ? 'What are the main comparison points?'
        : points.first.frontQuestion;

    final review = reviews['comparison'] is Map
        ? Map<String, dynamic>.from(reviews['comparison'] as Map)
        : <String, dynamic>{};

    return {
      'id': 'note-question-$noteId-comparison',
      'kind': 'question',
      'approved': true,
      '_noteDerived': true,
      'noteId': noteId,
      'notePointId': 'comparison',
      'subject': note['subject'],
      'chapter': note['chapter'] ?? '',
      'document': noteId,
      'sourceName': note['document']?.toString() ?? 'Study notes',
      'sourceType': note['sourceType']?.toString() ?? 'ai',
      'prompt': prompt,
      'studyPrompt': prompt,
      'answer': answer,
      'comparisonRows': comparisonRows,
      'comparisonSides': values,
      'evidence': points.first.evidence,
      'page': points.first.sourcePage,
      'topic': 'Comparison',
      'mode': 'Short answer',
      'responseFormat': 'Written answer',
      'difficulty': 'Manual',
      'due': review['due']?.toString() ?? today(),
      'rating': review['rating'] ?? 0,
      'interval': review['interval'] ?? 0,
      'recallSuccessDays': review['recallSuccessDays'] ?? const <String>[],
    };
  }

  StudyRecord _buildPointNoteQuestion(
    StudyRecord note,
    String noteId,
    VisualSummaryNode point,
    int index,
    Map<String, dynamic> reviews,
  ) {
    final pointId = point.id.isEmpty ? 'point-$index' : point.id;
    final review = reviews[pointId] is Map
        ? Map<String, dynamic>.from(reviews[pointId] as Map)
        : <String, dynamic>{};
    final prompt = point.frontQuestion.trim().isEmpty
        ? point.label
        : point.frontQuestion;

    return {
      'id': 'note-question-$noteId-$pointId',
      'kind': 'question',
      'approved': true,
      '_noteDerived': true,
      'noteId': noteId,
      'notePointId': pointId,
      'subject': note['subject'],
      'chapter': note['chapter'] ?? '',
      'document': noteId,
      'sourceName': note['document']?.toString() ?? 'Study notes',
      'sourceType': note['sourceType']?.toString() ?? 'ai',
      'prompt': prompt,
      'studyPrompt': prompt,
      'answer': point.detail,
      'evidence': point.evidence,
      'page': point.sourcePage,
      'imagePath': point.imagePath,
      'imageData': point.imageData,
      'topic': point.group,
      'mode': 'Short answer',
      'responseFormat': 'Written answer',
      'difficulty': 'Manual',
      'due': review['due']?.toString() ?? today(),
      'rating': review['rating'] ?? 0,
      'interval': review['interval'] ?? 0,
      'recallSuccessDays': review['recallSuccessDays'] ?? const <String>[],
    };
  }

  /// Records a review attempt for [question], rescheduling each underlying
  /// question or note point according to spaced-repetition rules.
  Future<void> rate(
    StudyRecord question,
    int rating,
    String mistake,
    String response, {
    String? session,
    String activity = 'practice',
  }) async {
    final sourceIds = List<String>.from(
      question['_sourceIds'] ?? [question['id']],
    );
    final questionById = {for (final item in questions) item['id']: item};
    final sources = sourceIds
        .map((id) => records[id] ?? questionById[id])
        .whereType<StudyRecord>()
        .toList();

    if (sources.isEmpty) {
      throw StateError(
        'The original question was removed. Start a new session.',
      );
    }

    final updates = <StudyRecord>[];
    final noteUpdates = <String, StudyRecord>{};
    final now = DateTime.now();

    for (final source in sources) {
      if (source['_noteDerived'] == true) {
        _applyNoteReview(source, rating, now, activity, noteUpdates);
      } else {
        updates.add(scheduledReview(source, rating, now, activity: activity));
      }
    }
    updates.addAll(noteUpdates.values);

    await change([
      ...updates,
      {
        'id': newId(),
        'kind': 'attempt',
        'question': question['id'],
        'questionIds': sourceIds,
        'subject': question['subject'],
        'rating': rating,
        'mistake': mistake,
        'response': response,
        'date': today(now),
        'timestamp': now.toUtc().toIso8601String(),
        'session': session ?? newId(),
        'chapter': question['chapter'] ?? '',
        'prompt': question['_sourceIds'] != null
            ? 'Matching round (${sourceIds.length} pairs)'
            : question['studyPrompt'] ?? question['prompt'],
        'format': question['responseFormat'],
        'activity': activity,
      },
    ], []);
  }

  /// Updates the embedded review map on a note record for a note-derived question.
  void _applyNoteReview(
    StudyRecord source,
    int rating,
    DateTime now,
    String activity,
    Map<String, StudyRecord> noteUpdates,
  ) {
    final noteId = source['noteId']?.toString() ?? '';
    final pointId = source['notePointId']?.toString() ?? '';
    final note = noteUpdates[noteId] ?? records[noteId];
    if (note == null) return;

    final scheduled = scheduledReview(source, rating, now, activity: activity);
    final reviews = note['reviews'] is Map
        ? Map<String, dynamic>.from(note['reviews'] as Map)
        : <String, dynamic>{};

    reviews[pointId] = {
      'rating': scheduled['rating'],
      'interval': scheduled['interval'],
      'recallSuccessDays': scheduled['recallSuccessDays'],
      'due': scheduled['due'],
    };
    noteUpdates[noteId] = {...note, 'reviews': reviews};
  }
}
