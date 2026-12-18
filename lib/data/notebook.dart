import 'review_schedule.dart';
import 'guest_import.dart';
import 'appearance.dart';
import 'subject_styles.dart';
import 'study_content.dart' show dueQuestions;
import 'visual_summary.dart';
import '../services/account_auth.dart';

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef StudyRecord = Map<String, dynamic>;
const explanationDepths = ['Quick review', 'Balanced', 'In-depth'];
const defaultExplanationDepth = 'Balanced';

String profileExplanationDepth(StudyRecord profile) {
  final saved = profile['explanationDepth']?.toString();
  if (explanationDepths.contains(saved)) return saved!;
  return switch (profile['level']?.toString()) {
    'Pre-university' => 'In-depth',
    'Postgraduate' || 'Professional' => 'In-depth',
    _ => defaultExplanationDepth,
  };
}

String explanationDepthInstruction(StudyRecord profile) => switch (
  profileExplanationDepth(profile)
) {
  'Quick review' =>
    'Keep only the essential ideas: use 2 to 3 short bullets and stay under about 45 words.',
  'In-depth' =>
    'Include definitions, reasoning, and useful context: use 4 to 7 short bullets and stay under about 140 words.',
  _ =>
    'Give clear standard detail: use 2 to 5 short bullets and stay under about 80 words.',
};
String today([DateTime? t]) =>
    (t ?? DateTime.now()).toLocal().toIso8601String().split('T').first;
int _idSequence = 0;
String newId() => '${DateTime.now().microsecondsSinceEpoch}-${_idSequence++}';

class Notebook extends ChangeNotifier {
  Notebook._(this.prefs, this.cloud);
  final SharedPreferences prefs;
  final bool cloud;
  bool active = false;
  bool get guest =>
      !cloud || FirebaseAuth.instance.currentUser?.isAnonymous == true;
  bool get profileComplete => profile['onboarded'] == true;
  bool get tutorialComplete => prefs.getBool('tutorialComplete') == true;
  Future<void> completeTutorial() async {
    await prefs.setBool('tutorialComplete', true);
    notifyListeners();
  }

  bool get guestTrialUsed => records.containsKey('guest-trial');
  bool get passwordAccount =>
      cloud &&
      FirebaseAuth.instance.currentUser!.providerData.any(
        (p) => p.providerId == 'password',
      );
  Map<String, StudyRecord> records = {};
  ThemeMode get theme =>
      ThemeMode.values.byName(prefs.getString('theme') ?? 'system');
  Future<void> setTheme(ThemeMode m) async {
    await prefs.setString('theme', m.name);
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

  static Future<Notebook> open() async {
    const key = String.fromEnvironment('FIREBASE_API_KEY');
    final configured =
        key.isNotEmpty ||
        await const MethodChannel('askagain/config')
                .invokeMethod<bool>('configured') ==
            true;
    if (key.isNotEmpty) {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: key,
          appId: String.fromEnvironment('FIREBASE_APP_ID'),
          messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID'),
          projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
        ),
      );
    }
    if (configured && key.isEmpty) await Firebase.initializeApp();
    if (configured) {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
      );
    }
    final b = Notebook._(await SharedPreferences.getInstance(), configured);
    if ((b.cloud && FirebaseAuth.instance.currentUser != null) ||
        (!b.cloud &&
            b.prefs.getBool('localOpen') == true &&
            b.prefs.getBool('guestChosen') == true)) {
      await b.load();
    }
    return b;
  }

  CollectionReference<StudyRecord> get collection => FirebaseFirestore.instance
      .collection('users')
      .doc(FirebaseAuth.instance.currentUser!.uid)
      .collection('records');
  List<StudyRecord> rows(String kind) =>
      records.values.where((e) => e['kind'] == kind).toList();
  StudyRecord get profile => records['profile'] ?? {};
  Future<void> load({bool notify = true}) async {
    if (cloud) {
      final snap = await collection.get();
      records = {for (final d in snap.docs) d.id: d.data()};
    } else {
      final data = jsonDecode(prefs.getString('notebook') ?? '{}') as Map;
      records = data.map(
        (k, v) => MapEntry(k as String, StudyRecord.from(v as Map)),
      );
      await prefs.setBool('localOpen', true);
    }
    active = true;
    if (cloud) await _resumeGuestImport();
    if (profile.isNotEmpty && profile['explanationDepth'] == null) {
      final migrated = {...profile, 'explanationDepth': profileExplanationDepth(profile)};
      migrated.remove('level');
      await save(migrated);
    }
    final styles = missingSubjectStyles(rows('subject'));
    if (styles.isNotEmpty) await change(styles, []);
    if (notify) notifyListeners();
  }

  Future<void> startGuest() async {
    if (cloud && FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
    await load(notify: false);
    if (!cloud) await prefs.setBool('guestChosen', true);
    if (cloud && guest && prefs.getString('notebook') != null) {
      final local = jsonDecode(prefs.getString('notebook')!) as Map;
      final imported = local.values
          .map((r) => StudyRecord.from(r as Map))
          .where((r) => !records.containsKey(r['id']))
          .toList();
      await change(imported, []);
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

  void requireCloud() {
    if (!cloud) {
      throw StateError(
        'Account services will be available after Firebase is connected. Use Try as guest to explore.',
      );
    }
  }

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

  Future<void> _acceptCredential(
    AuthCredential credential, {
    bool register = false,
  }) async {
    final auth = FirebaseAuth.instance;
    await _rememberGuest();
    final current = auth.currentUser;
    if (shouldLinkGuestCredential(
      anonymous: current?.isAnonymous == true,
      registering: register,
      provider: credential.providerId,
    )) {
      try {
        await current!.linkWithCredential(credential);
      } on FirebaseAuthException catch (e) {
        if (![
          'credential-already-in-use',
          'email-already-in-use',
        ].contains(e.code)) {
          rethrow;
        }
        if (register) rethrow;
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

  Future<void> googleLogin() async {
    requireCloud();
    await _acceptCredential(await AccountAuth.googleCredential());
    final displayName = FirebaseAuth.instance.currentUser!.displayName;
    if (displayName != null && (profile['name'] ?? '').toString().isEmpty) {
      await save({...profile, 'name': displayName});
    }
  }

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

  Future<void> deleteAccount(String? password) async {
    if (cloud) {
      await AccountAuth.reauthenticate(password);
      // Read the authoritative cloud snapshot, including records created on another phone.
      final snapshot = await collection.get();
      for (var i = 0; i < snapshot.docs.length; i += 400) {
        final batch = FirebaseFirestore.instance.batch();
        for (final doc in snapshot.docs.skip(i).take(400)) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
      await FirebaseFirestore.instance
          .collection('users')
          .doc(FirebaseAuth.instance.currentUser!.uid)
          .delete();
      await FirebaseAuth.instance.currentUser!.delete();
    }
    await prefs.remove('notebook');
    await prefs.remove('pendingGuestImport');
    await prefs.setBool('localOpen', false);
    records = {};
    active = false;
    notifyListeners();
  }

  Future<void> logout() async {
    if (cloud) await FirebaseAuth.instance.signOut();
    await prefs.setBool('localOpen', false);
    active = false;
    records = {};
    notifyListeners();
  }

  Future<void> save(StudyRecord row) => change([row], []);
  Future<void> change(List<StudyRecord> updates, List<String> deletes) async {
    updates = styledSubjectUpdates(records, updates);
    if (cloud) {
      final operations = <void Function(WriteBatch)>[
        for (final id in deletes) (batch) => batch.delete(collection.doc(id)),
        for (final row in updates)
          (batch) => batch.set(collection.doc(row['id']), row),
      ];
      for (var start = 0; start < operations.length; start += 400) {
        final batch = FirebaseFirestore.instance.batch();
        for (final apply in operations.skip(start).take(400)) {
          apply(batch);
        }
        await batch.commit();
      }
    }
    for (final id in deletes) {
      records.remove(id);
    }
    for (final row in updates) {
      records[row['id']] = row;
    }
    if (!cloud) await prefs.setString('notebook', jsonEncode(records));
    notifyListeners();
  }

  List<StudyRecord> get questions {
    final saved = rows('question').where((q) => q['approved'] == true).toList();
    final noteQuestions = <StudyRecord>[];
    final notes = [...rows('studyNote'), ...rows('visualSummary')];
    for (final note in notes) {
      final noteId = note['id']?.toString() ?? '';
      if (noteId.isEmpty) continue;
      final reviews = note['reviews'] is Map
          ? Map<String, dynamic>.from(note['reviews'] as Map)
          : <String, dynamic>{};
      final nodes = note['nodes'] as List? ?? const [];
      final points = <VisualSummaryNode>[];
      for (var index = 0; index < nodes.length; index++) {
        final value = nodes[index];
        if (value is! Map) continue;
        final point = VisualSummaryNode.fromMap(value);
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
      if (note['style'] == 'Compare' && points.isNotEmpty) {
        final sides = points
            .map((point) => point.group.trim())
            .where((side) => side.isNotEmpty)
            .toSet()
            .toList();
        final rows = <String, Map<String, String>>{};
        for (final point in points) {
          final row = rows.putIfAbsent(point.label, () => {});
          final side = point.group.trim().isEmpty ? 'Idea' : point.group.trim();
          row[side] = row.containsKey(side)
              ? '${row[side]}; ${point.detail}'
              : point.detail;
        }
        final comparisonRows = [
          for (final entry in rows.entries)
            {'feature': entry.key, 'values': entry.value},
        ];
        final values = sides.isEmpty ? ['Idea'] : sides;
        final answer = rows.entries
            .map(
              (entry) =>
                  '${entry.key}\n${values.map((side) => '$side: ${entry.value[side] ?? '—'}').join('\n')}',
            )
            .join('\n\n');
        final id = 'note-question-$noteId-comparison';
        final review = reviews['comparison'] is Map
            ? Map<String, dynamic>.from(reviews['comparison'] as Map)
            : <String, dynamic>{};
        noteQuestions.add({
          'id': id,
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
          'prompt': sides.length >= 2
              ? 'How do ${sides.join(' and ')} compare across these features?'
              : points.first.frontQuestion.trim().isEmpty
              ? 'What are the main comparison points?'
              : points.first.frontQuestion,
          'studyPrompt': sides.length >= 2
              ? 'How do ${sides.join(' and ')} compare across these features?'
              : points.first.frontQuestion.trim().isEmpty
              ? 'What are the main comparison points?'
              : points.first.frontQuestion,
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
        });
        continue;
      }
      for (var index = 0; index < points.length; index++) {
        final point = points[index];
        final pointId = point.id.isEmpty ? 'point-$index' : point.id;
        final review = reviews[pointId] is Map
            ? Map<String, dynamic>.from(reviews[pointId] as Map)
            : <String, dynamic>{};
        noteQuestions.add({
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
          'prompt': point.frontQuestion.trim().isEmpty
              ? point.label
              : point.frontQuestion,
          'studyPrompt': point.frontQuestion.trim().isEmpty
              ? point.label
              : point.frontQuestion,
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
        });
      }
    }
    return [...saved, ...noteQuestions];
  }

  List<String> noteQuestionIds(String noteId) => questions
      .where((q) => q['_noteDerived'] == true && q['noteId'] == noteId)
      .map((q) => q['id'] as String)
      .toList();
  List<StudyRecord> get due => dueQuestions(questions, today());
  Future<void> rate(
    StudyRecord q,
    int rating,
    String mistake,
    String response, {
    String? session,
    String activity = 'practice',
  }) async {
    final ids = List<String>.from(q['_sourceIds'] ?? [q['id']]);
    final questionById = {
      for (final question in questions) question['id']: question,
    };
    final sources = ids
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
        final noteId = source['noteId']?.toString() ?? '';
        final pointId = source['notePointId']?.toString() ?? '';
        final note = noteUpdates[noteId] ?? records[noteId];
        if (note == null) continue;
        final review = scheduledReview(
          source,
          rating,
          now,
          activity: activity,
        );
        final reviews = note['reviews'] is Map
            ? Map<String, dynamic>.from(note['reviews'] as Map)
            : <String, dynamic>{};
        reviews[pointId] = {
          'rating': review['rating'],
          'interval': review['interval'],
          'recallSuccessDays': review['recallSuccessDays'],
          'due': review['due'],
        };
        noteUpdates[noteId] = {...note, 'reviews': reviews};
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
        'question': q['id'],
        'questionIds': ids,
        'subject': q['subject'],
        'rating': rating,
        'mistake': mistake,
        'response': response,
        'date': today(now),
        'timestamp': now.toUtc().toIso8601String(),
        'session': session ?? newId(),
        'chapter': q['chapter'] ?? '',
        'prompt': q['_sourceIds'] != null
            ? 'Matching round (${ids.length} pairs)'
            : q['studyPrompt'] ?? q['prompt'],
        'format': q['responseFormat'],
        'activity': activity,
      },
    ], []);
  }
}
