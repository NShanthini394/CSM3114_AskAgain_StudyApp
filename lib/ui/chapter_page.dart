import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/study_content.dart';
import 'common.dart';
import 'create_notes_page.dart';
import 'learning_page.dart';
import 'practice_page.dart';
import 'visual_notes_page.dart';

/// Hub page for a single chapter, providing entry points to study questions and notes.
class ChapterPage extends StatelessWidget {
  const ChapterPage({super.key, required this.subject, required this.chapter});

  final String subject;
  final String chapter;

  // --- Helpers ---

  int _countChapterNotes(Notebook book) {
    final allNotes = [...book.rows('studyNote'), ...book.rows('visualSummary')];
    return allNotes
        .where(
          (note) => note['subject'] == subject && note['chapter'] == chapter,
        )
        .length;
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final title = chapter.isEmpty
        ? 'Unassigned Chapter'
        : book.records[chapter]?['name'] ?? 'Chapter';
    final questionCount = scopedQuestions(
      book.questions,
      subject,
      chapter,
    ).length;
    final notesCount = _countChapterNotes(book);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: PageBody([
        FilledButton.icon(
          onPressed: questionCount == 0
              ? null
              : () => context.open(
                  LearningPage(subject: subject, chapter: chapter),
                ),
          icon: const Icon(Icons.menu_book_outlined),
          label: const Text('Read & Learn'),
        ),
        OutlinedButton.icon(
          onPressed: questionCount == 0
              ? null
              : () => context.open(
                  PracticePage(subject: subject, chapter: chapter),
                ),
          icon: const Icon(Icons.play_arrow),
          label: const Text('Practice'),
        ),
        Text(
          '$questionCount ${questionCount == 1 ? 'question' : 'questions'} in this chapter',
        ),
        const TitleLine('Notes'),
        OutlinedButton.icon(
          onPressed: () =>
              context.open(CreateNotesPage(subject: subject, chapter: chapter)),
          icon: const Icon(Icons.add),
          label: const Text('Create Notes'),
        ),
        OutlinedButton.icon(
          onPressed: () => context.open(
            VisualNotesLibraryPage(subject: subject, chapter: chapter),
          ),
          icon: const Icon(Icons.collections_bookmark_outlined),
          label: Text('Notes in this chapter ($notesCount)'),
        ),
      ]),
    );
  }
}
