import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/study_content.dart';
import 'chapter_page.dart';
import 'common.dart';
import 'revision_history_page.dart';

/// Displays overall mastery progress across subjects, chapters, and recent
/// revision sessions.
class ProgressPage extends StatelessWidget {
  const ProgressPage({super.key});

  // --- UI Builders ---

  Widget _buildSubjectCard(
    BuildContext context,
    Notebook book,
    StudyRecord subject,
  ) {
    final questions = book.questions
        .where((question) => question['subject'] == subject['id'])
        .toList();
    final masteredCount = questions
        .where((question) => question['rating'] == 3)
        .length;
    final chapters = [
      {'id': '', 'name': 'Unassigned chapter'},
      ...book
          .rows('chapter')
          .where((chapter) => chapter['subject'] == subject['id']),
    ];

    return Card(
      child: ExpansionTile(
        title: Text(subject['name']),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$masteredCount of ${questions.length} mastered'),
            LinearProgressIndicator(
              value: questions.isEmpty ? 0 : masteredCount / questions.length,
            ),
          ],
        ),
        children: [
          if (questions.isEmpty)
            const ListTile(
              subtitle: Text('No approved questions in this subject yet.'),
            ),
          for (final chapter in chapters)
            _buildChapterTile(context, questions, subject['id'], chapter),
        ],
      ),
    );
  }

  Widget _buildChapterTile(
    BuildContext context,
    List<StudyRecord> subjectQuestions,
    String subjectId,
    Map<String, dynamic> chapter,
  ) {
    final chapterQuestions = scopedQuestions(
      subjectQuestions,
      subjectId,
      chapter['id'],
    );
    if (chapterQuestions.isEmpty) return const SizedBox.shrink();

    final masteredCount = chapterQuestions
        .where((question) => question['rating'] == 3)
        .length;
    return ListTile(
      title: Text(chapter['name']),
      subtitle: Text('$masteredCount of ${chapterQuestions.length} mastered'),
      onTap: () =>
          context.open(ChapterPage(subject: subjectId, chapter: chapter['id'])),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final attempts = book.rows('attempt');
    final subjects = book.rows('subject');
    final sessions = revisionSessions(attempts);
    final studyDays = attempts.map((attempt) => attempt['date']).toSet().length;

    return PageBody([
      Text(
        '${book.questions.length} questions • ${book.due.length} due • $studyDays study ${studyDays == 1 ? 'day' : 'days'}',
      ),
      const TitleLine('Subject Progress'),
      if (subjects.isEmpty)
        const Text(
          'Add a subject and create notes or questions to start tracking your progress.',
        ),
      for (final subject in subjects) _buildSubjectCard(context, book, subject),
      const TitleLine('Recent Sessions'),
      if (sessions.isEmpty)
        const Text('Your revision sessions will appear here.'),
      for (final session in sessions.take(3)) SessionTile(session: session),
      TextButton(
        onPressed: () => context.open(const RevisionHistoryPage()),
        child: const Text('View history'),
      ),
    ]);
  }
}
