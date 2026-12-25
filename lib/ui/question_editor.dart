import 'package:material_ui/material_ui.dart';

import '../data/notebook.dart';
import '../services/reminders.dart';
import 'chapter_selector.dart';
import 'common.dart';

/// Form screen for creating, editing, or deleting a study question.
class QuestionEditor extends StatefulWidget {
  const QuestionEditor({
    super.key,
    required this.subject,
    this.question,
    this.document,
    this.chapter,
  });

  final String subject;
  final StudyRecord? question;
  final String? document;
  final String? chapter;

  @override
  State<QuestionEditor> createState() => _QuestionEditorState();
}

class _QuestionEditorState extends State<QuestionEditor> {
  final _formKey = GlobalKey<FormState>();
  late final _promptController = TextEditingController(
    text: widget.question?['studyPrompt'] ?? widget.question?['prompt'] ?? '',
  );
  late final _answerController = TextEditingController(
    text: widget.question?['answer'] ?? '',
  );
  late String _chapter = widget.question?['chapter'] ?? widget.chapter ?? '';
  bool _saving = false;
  String _error = '';

  // --- Lifecycle ---

  @override
  void dispose() {
    _promptController.dispose();
    _answerController.dispose();
    super.dispose();
  }

  // --- Actions ---

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = '';
    });

    try {
      final book = context.book;
      final documentId = widget.question?['document'] ?? widget.document;
      final trimmedPrompt = _promptController.text.trim();
      final trimmedAnswer = _answerController.text.trim();

      final record = <String, dynamic>{
        ...?widget.question,
        'id': widget.question?['id'] ?? newId(),
        'kind': 'question',
        'subject': widget.subject,
        'chapter': _chapter,
        'prompt': trimmedPrompt,
        'studyPrompt': trimmedPrompt,
        'answer': trimmedAnswer,
        'document': documentId,
        'approved':
            documentId == null || book.records[documentId]?['final'] == true,
        'due': widget.question?['due'] ?? today(),
      };

      // Retain validated numerical metadata only when its answer scheme is unchanged.
      if (trimmedAnswer != widget.question?['answer']) {
        record.remove('numeric');
        record.remove('unit');
        record.remove('tolerance');
      }

      record['responseFormat'] = record['mode'] == 'Programming'
          ? 'Code answer'
          : record['numeric'] != null
          ? 'Numerical answer'
          : 'Written answer';

      // Clear derived practice-mode fields so they are regenerated cleanly.
      record.remove('blanks');
      record.remove('pairs');
      record.remove('_derived');
      record.remove('_sourceIds');

      await book.save(record);
      await Reminders.refresh(book);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await confirm(
      context,
      'Delete question?',
      'This removes it from revision.',
    );
    if (!confirmed || !mounted) return;

    final book = context.book;
    setState(() => _saving = true);
    try {
      await book.change([], [widget.question!['id']]);
      await Reminders.refresh(book);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) context.message(error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // --- UI ---

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.question == null ? 'New Question' : 'Edit Question'),
      actions: [
        if (widget.question != null)
          IconButton(
            tooltip: 'Delete question',
            icon: const Icon(Icons.delete_outline),
            onPressed: _saving ? null : _delete,
          ),
      ],
    ),
    body: Form(
      key: _formKey,
      child: PageBody([
        TextFormField(
          controller: _promptController,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Question'),
          validator: (value) =>
              (value ?? '').trim().isEmpty ? 'Enter a question' : null,
        ),
        TextFormField(
          controller: _answerController,
          minLines: 4,
          maxLines: 10,
          decoration: const InputDecoration(labelText: 'Answer'),
          validator: (value) =>
              (value ?? '').trim().isEmpty ? 'Enter an answer' : null,
        ),
        ChapterSelector(
          subject: widget.subject,
          value: _chapter,
          onChanged: (value) => setState(() => _chapter = value),
        ),
        if (_error.isNotEmpty)
          Text(
            _error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save question'),
        ),
      ]),
    ),
  );
}
