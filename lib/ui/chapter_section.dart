import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/study_content.dart';
import 'chapter_page.dart';
import 'chapter_selector.dart';
import 'common.dart';

/// Displays the list of chapters for a [subject] along with an "Add chapter" action.
class ChapterSection extends StatelessWidget {
  const ChapterSection({super.key, required this.subject});

  final String subject;

  // --- Actions ---

  Future<void> _addChapter(BuildContext context, Notebook book) async {
    final name = await input(context, 'Chapter name');
    if (name == null) return;

    try {
      await book.save({
        'id': newId(),
        'kind': 'chapter',
        'subject': subject,
        'name': name,
      });
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  // --- UI Builders ---

  Widget _buildChapterTile(
    BuildContext context,
    Notebook book,
    Map<String, dynamic> chapter,
  ) {
    final chapterId = chapter['id'] as String;
    final questionCount = scopedQuestions(
      book.questions,
      subject,
      chapterId,
    ).length;

    return ListTile(
      leading: const Icon(Icons.menu_book_outlined),
      title: Text(chapter['name']),
      subtitle: Text('$questionCount questions'),
      onTap: () =>
          context.open(ChapterPage(subject: subject, chapter: chapterId)),
      trailing: chapterId.isEmpty
          ? null
          : PopupMenuButton<String>(
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'Rename', child: Text('Rename')),
                PopupMenuItem(value: 'Remove', child: Text('Remove')),
              ],
              onSelected: (action) => manageChapter(context, chapter, action),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final chapters = book
        .rows('chapter')
        .where((chapter) => chapter['subject'] == subject)
        .toList();

    final displayChapters = <Map<String, dynamic>>[
      {'id': '', 'name': 'Unassigned chapter'},
      ...chapters,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const TitleLine('Chapters'),
        TextButton.icon(
          onPressed: () => _addChapter(context, book),
          icon: const Icon(Icons.add),
          label: const Text('Add chapter'),
        ),
        for (final chapter in displayChapters)
          _buildChapterTile(context, book, chapter),
      ],
    );
  }
}
