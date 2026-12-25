import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import 'common.dart';

/// Dropdown selector for choosing or creating a chapter within a [subject].
class ChapterSelector extends StatelessWidget {
  const ChapterSelector({
    super.key,
    required this.subject,
    required this.value,
    required this.onChanged,
  });

  final String subject;
  final String value;
  final ValueChanged<String> onChanged;

  // --- Actions ---

  Future<void> _addChapter(BuildContext context, Notebook book) async {
    final name = await input(context, 'Chapter name');
    if (name == null) return;

    try {
      final id = newId();
      await book.save({
        'id': id,
        'kind': 'chapter',
        'subject': subject,
        'name': name,
      });
      if (context.mounted) onChanged(id);
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final chapters = book
        .rows('chapter')
        .where((chapter) => chapter['subject'] == subject)
        .toList();
    final selectedChapterId = chapters.any((chapter) => chapter['id'] == value)
        ? value
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('$subject-$selectedChapterId'),
          initialValue: selectedChapterId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Chapter'),
          items: [
            const DropdownMenuItem(
              value: '',
              child: Text('Unassigned chapter'),
            ),
            for (final chapter in chapters)
              DropdownMenuItem(
                value: chapter['id'] as String,
                child: Text(chapter['name']),
              ),
          ],
          onChanged: (selected) => onChanged(selected!),
        ),
        TextButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Add chapter'),
          onPressed: () => _addChapter(context, book),
        ),
      ],
    );
  }
}

/// Renames or removes [chapter], reassigning its questions and notes to
/// "Unassigned chapter" when deleted.
Future<void> manageChapter(
  BuildContext context,
  StudyRecord chapter,
  String action,
) async {
  final book = context.book;
  try {
    if (action == 'Rename') {
      final name = await input(context, 'Chapter name', chapter['name']);
      if (name != null) {
        await book.save({...chapter, 'name': name});
      }
      return;
    }

    final confirmed = await confirm(
      context,
      'Remove chapter?',
      'Its questions and notes will move to Unassigned chapter.',
    );
    if (!confirmed) return;

    final reassignedRecords = book.records.values
        .where((record) => record['chapter'] == chapter['id'])
        .map((record) => <String, dynamic>{...record, 'chapter': ''})
        .toList();
    await book.change(reassignedRecords, [chapter['id']]);
  } catch (error) {
    if (context.mounted) context.message(error);
  }
}
