import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import 'common.dart';
import 'exam_editor_page.dart';
import 'practice_page.dart';

/// Displays scheduled exam goals with countdowns and subject revision progress.
class ExamsPage extends StatelessWidget {
  const ExamsPage({super.key});

  // --- Helpers ---

  String _remainingLabel(int daysRemaining) {
    if (daysRemaining < 0) return 'Completed';
    if (daysRemaining == 0) return 'Today';
    if (daysRemaining == 1) return 'Tomorrow';
    return '$daysRemaining days remaining';
  }

  // --- Actions ---

  Future<void> _deleteExam(
    BuildContext context,
    Notebook book,
    StudyRecord exam,
  ) async {
    final confirmed = await confirm(context, 'Delete exam?', exam['name']);
    if (!confirmed) return;

    try {
      await book.change([], [exam['id']]);
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  // --- UI Builders ---

  Widget _buildExamCard(
    BuildContext context,
    Notebook book,
    StudyRecord exam,
    DateTime todayDate,
  ) {
    final subjectQuestions = book.questions
        .where((question) => question['subject'] == exam['subject'])
        .toList();
    final understoodCount = subjectQuestions
        .where((question) => (question['rating'] ?? -1) >= 2)
        .length;
    final daysRemaining = DateTime.parse(exam['date'])
        .difference(todayDate)
        .inDays;
    final subjectName =
        book.records[exam['subject']]?['name'] ?? 'Unavailable subject';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TitleLine(exam['name']),
            const SizedBox(height: 8),
            Text(
              'Subject: $subjectName',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              '${examDate(exam['date'])} • ${_remainingLabel(daysRemaining)}',
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: subjectQuestions.isEmpty
                  ? 0
                  : understoodCount / subjectQuestions.length,
            ),
            Text(
              '$understoodCount of ${subjectQuestions.length} questions understood or mastered',
            ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: subjectQuestions.isEmpty
                      ? null
                      : () => context.open(
                          PracticePage(subject: exam['subject']),
                        ),
                  child: const Text('Revise Subject'),
                ),
                TextButton(
                  onPressed: () => context.open(ExamEditorPage(exam: exam)),
                  child: const Text('Edit'),
                ),
                TextButton(
                  onPressed: () => _deleteExam(context, book, exam),
                  child: const Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final hasSubjects = book.rows('subject').isNotEmpty;
    final exams = book.rows('exam')
      ..sort((a, b) => a['date'].compareTo(b['date']));
    final todayDate = DateTime.parse(today());

    return Scaffold(
      appBar: AppBar(title: const Text('Exam Goals')),
      body: PageBody([
        FilledButton.icon(
          onPressed: hasSubjects
              ? () => context.open(const ExamEditorPage())
              : null,
          icon: const Icon(Icons.add),
          label: const Text('Add exam'),
        ),
        if (!hasSubjects)
          const Text('Create a subject before scheduling an exam.'),
        if (exams.isEmpty)
          const Text(
            'Your scheduled exams will appear here with their subjects.',
          ),
        for (final exam in exams)
          _buildExamCard(context, book, exam, todayDate),
      ]),
    );
  }
}
