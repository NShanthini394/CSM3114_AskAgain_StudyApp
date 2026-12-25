import 'package:material_ui/material_ui.dart';

import 'common.dart';
import 'question_editor.dart';

/// Entry screen for adding a new question to a [subject] and optional [chapter].
class CreateQuestionPage extends StatelessWidget {
  const CreateQuestionPage({super.key, required this.subject, this.chapter});

  final String subject;
  final String? chapter;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Question')),
      body: PageBody([
        const TitleLine('Write a question for your revision set.'),
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: const Text('Write Q&A Manually'),
          subtitle: const Text('Enter your own question and answer.'),
          onTap: () =>
              context.open(QuestionEditor(subject: subject, chapter: chapter)),
        ),
      ]),
    );
  }
}
