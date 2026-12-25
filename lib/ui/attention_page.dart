import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/attention.dart';
import '../data/heading_case.dart';
import '../data/notebook.dart';
import 'common.dart';
import 'learning_page.dart';
import 'practice_page.dart';

/// Displays grouped categories of questions that currently need focused revision.
class NeedsAttentionSection extends StatelessWidget {
  const NeedsAttentionSection({super.key});

  // --- UI Builders ---

  Widget _buildGroupCard(BuildContext context, AttentionGroup group) {
    final count = group.questions.length;
    return Card(
      child: ListTile(
        title: Text(headingCase(group.reason)),
        subtitle: Text('$count ${count == 1 ? 'question' : 'questions'}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.open(AttentionPage(reason: group.reason)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final groups = attentionGroups(book.questions, book.rows('attempt'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitleLine('Needs Attention'),
        const SizedBox(height: 8),
        if (groups.isEmpty)
          const Text(
            'Questions you mark as difficult, or rate “Forgot” or '
            '“Partially remembered,” will appear here for focused revision.',
          )
        else ...[
          const Text('Tap a difficulty to learn or practise its questions.'),
          for (final group in groups) _buildGroupCard(context, group),
        ],
      ],
    );
  }
}

/// Lists all questions matching a specific attention [reason] with quick
/// actions to learn or practise them.
class AttentionPage extends StatelessWidget {
  const AttentionPage({super.key, required this.reason});

  final String reason;

  // --- UI Builders ---

  Widget _buildQuestionCard(
    BuildContext context,
    Notebook book,
    Map<String, dynamic> question,
  ) {
    final subjectName = book.records[question['subject']]?['name'] ?? 'Subject';
    final chapterName =
        book.records[question['chapter']]?['name'] ?? 'Unassigned chapter';

    return Card(
      child: ListTile(
        title: Text(question['studyPrompt'] ?? question['prompt']),
        subtitle: Text('$subjectName • $chapterName'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () =>
            context.open(LearningPage(questionIds: {question['id'] as String})),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final groups = attentionGroups(book.questions, book.rows('attempt'));
    final questions = groups
        .where((group) => group.reason == reason)
        .expand((group) => group.questions)
        .toList();
    final questionIds = questions.map((q) => q['id'] as String).toSet();

    return Scaffold(
      appBar: AppBar(title: Text(headingCase(reason))),
      body: PageBody([
        if (questions.isEmpty)
          const Text('No questions currently need attention in this category.')
        else ...[
          TitleLine(
            '${questions.length} ${questions.length == 1 ? 'Question Needs' : 'Questions Need'} Attention',
          ),
          const Text(
            'Based on each question’s latest practice rating or difficulty. '
            'Repeated attempts count once. A new practice attempt replaces '
            'the previous result; mastered questions leave this list.',
          ),
          FilledButton.icon(
            onPressed: () =>
                context.open(LearningPage(questionIds: questionIds)),
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text('Learn these questions'),
          ),
          OutlinedButton.icon(
            onPressed: () =>
                context.open(PracticePage(questionIds: questionIds)),
            icon: const Icon(Icons.edit_note),
            label: const Text('Practise these questions'),
          ),
          for (final question in questions)
            _buildQuestionCard(context, book, question),
        ],
      ]),
    );
  }
}
