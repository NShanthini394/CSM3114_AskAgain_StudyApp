import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/visual_summary.dart';
import '../services/note_image_store.dart';
import '../services/reminders.dart';
import 'chapter_section.dart';
import 'common.dart';
import 'create_notes_page.dart';
import 'learning_page.dart';
import 'practice_page.dart';
import 'subject_folders.dart';

/// Top-level tab listing all subject folders with an action to add new ones.
class SubjectsPage extends StatelessWidget {
  const SubjectsPage({super.key});

  Future<void> _addSubject(BuildContext context, Notebook book) async {
    final name = await input(context, 'Subject name');
    if (name == null) return;
    try {
      await book.save({'id': newId(), 'kind': 'subject', 'name': name});
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final subjects = book.rows('subject');

    return PageBody([
      FilledButton.icon(
        onPressed: () => _addSubject(context, book),
        icon: const Icon(Icons.add),
        label: const Text('Add Subject'),
      ),
      SubjectFolders(
        subjects: subjects,
        onOpen: (subject) => context.open(SubjectPage(id: subject['id'])),
      ),
      if (subjects.isEmpty)
        const Text(
          'No subjects yet. Tap "Add Subject" above to organise your notes and questions.',
        ),
    ]);
  }
}

/// Detail screen for a single subject, exposing learning, practice, chapters,
/// notes creation, and rename/delete management actions.
class SubjectPage extends StatelessWidget {
  const SubjectPage({super.key, required this.id});

  final String id;

  // --- Actions ---

  /// Handles overflow menu actions ('Rename' or 'Delete') for this subject.
  Future<void> modify(BuildContext context, String action) async {
    final book = context.book;
    final subject = book.records[id];
    if (subject == null) return;

    try {
      if (action == 'Rename') {
        final name = await input(context, 'Rename subject', subject['name']);
        if (name != null) await book.save({...subject, 'name': name});
      } else {
        await _deleteSubject(context, book);
      }
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  Future<void> _deleteSubject(BuildContext context, Notebook book) async {
    final confirmed = await confirm(
      context,
      'Delete subject?',
      'Its questions, notes, exams and history will also be deleted.',
    );
    if (!confirmed || !context.mounted) return;

    // Preserve generation receipts so daily/guest usage accounting stays intact.
    final receipts = book
        .rows('document')
        .where((document) => document['subject'] == id)
        .map(
          (document) => <String, dynamic>{
            'id': document['id'],
            'kind': 'generationReceipt',
          },
        )
        .toList();
    final retainedIds = receipts.map((receipt) => receipt['id']).toSet();

    final removedRecords = book.records.values
        .where(
          (record) =>
              (record['subject'] == id || record['id'] == id) &&
              !retainedIds.contains(record['id']),
        )
        .toList();

    final imagePaths = <String>[];
    for (final record in removedRecords) {
      for (final node
          in (record['nodes'] as List? ?? const []).whereType<Map>()) {
        final path = VisualSummaryNode.fromMap(node).imagePath;
        if (path != null) imagePaths.add(path);
      }
    }

    final idsToRemove = removedRecords
        .map((record) => record['id'] as String)
        .toList();
    await book.change(receipts, idsToRemove);

    for (final path in imagePaths) {
      try {
        await NoteImageStore.delete(path);
      } catch (_) {}
    }

    await Reminders.refresh(book);
    if (context.mounted) Navigator.pop(context);
  }

  // --- UI ---

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final subject = book.records[id];
    if (subject == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Subject')),
        body: const Center(child: Text('This subject is no longer available.')),
      );
    }

    final questionCount = book.questions
        .where((question) => question['subject'] == id)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: Text(subject['name']),
        actions: [
          PopupMenuButton<String>(
            onSelected: (action) => modify(context, action),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'Rename', child: Text('Rename')),
              PopupMenuItem(value: 'Delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
      body: PageBody([
        FilledButton.icon(
          onPressed: () => context.open(LearningPage(subject: id)),
          icon: const Icon(Icons.menu_book_outlined),
          label: const Text('Read & Learn'),
        ),
        OutlinedButton.icon(
          onPressed: questionCount == 0
              ? null
              : () => context.open(PracticePage(subject: id)),
          icon: const Icon(Icons.play_arrow),
          label: const Text('Practice'),
        ),
        ChapterSection(subject: id),
        const TitleLine('Notes'),
        OutlinedButton.icon(
          onPressed: () => context.open(CreateNotesPage(subject: id)),
          icon: const Icon(Icons.auto_awesome),
          label: const Text('Create Notes'),
        ),
      ]),
    );
  }
}
