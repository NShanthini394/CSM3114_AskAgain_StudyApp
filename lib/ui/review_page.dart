import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/subject_styles.dart';
import '../services/reminders.dart';
import 'app_palette.dart';
import 'common.dart';
import 'question_editor.dart';

/// Displays a generated or draft question set so learners can edit, include/exclude,
/// group into suggested chapters, and finalise questions for revision.
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, required this.id});

  final String id;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  bool _busy = false;

  // --- Actions ---

  Future<void> _applySuggestedChapters(
    Notebook book,
    StudyRecord document,
    List<StudyRecord> questions,
  ) async {
    final labels = questions
        .where((question) => (question['chapter'] ?? '') == '')
        .map(
          (question) => (question['suggestedChapter'] ?? '').toString().trim(),
        )
        .where((label) => label.isNotEmpty)
        .toSet();

    final summary = labels
        .map(
          (name) =>
              '$name • ${questions.where((question) => (question['suggestedChapter'] ?? '').toString().trim() == name).length} questions',
        )
        .join('\n');

    final confirmed = await confirm(
      context,
      'Organise suggested chapters?',
      summary,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    final chapterIdsByName = <String, String>{};
    final updates = <StudyRecord>[];

    for (final name in labels) {
      final existing = book
          .rows('chapter')
          .where(
            (chapter) =>
                chapter['subject'] == document['subject'] &&
                chapter['name'].toString().toLowerCase() == name.toLowerCase(),
          )
          .toList();
      final chapterId = existing.isEmpty
          ? newId()
          : existing.first['id'] as String;
      chapterIdsByName[name] = chapterId;

      if (existing.isEmpty) {
        updates.add({
          'id': chapterId,
          'kind': 'chapter',
          'name': name,
          'subject': document['subject'],
        });
      }
    }

    for (final question in questions) {
      final suggestedName = (question['suggestedChapter'] ?? '')
          .toString()
          .trim();
      final chapterId = chapterIdsByName[suggestedName];
      if ((question['chapter'] ?? '') == '' && chapterId != null) {
        updates.add({...question, 'chapter': chapterId});
      }
    }

    try {
      await book.change(updates, []);
    } catch (error) {
      if (mounted) context.message(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleInclude(
    Notebook book,
    StudyRecord question,
    bool? included,
  ) async {
    try {
      await book.save({...question, 'include': included == true});
    } catch (error) {
      if (mounted) context.message(error);
    }
  }

  Future<void> _finaliseSet(
    Notebook book,
    StudyRecord document,
    List<StudyRecord> questions,
    int includedCount,
  ) async {
    final confirmed = await confirm(
      context,
      'Finalise for revision?',
      'Approve $includedCount ${includedCount == 1 ? 'question' : 'questions'} and add them to your revision queue.',
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      await book.change([
        {...document, 'final': true},
        for (final question in questions)
          {...question, 'approved': question['include'] != false},
      ], []);
      await Reminders.refresh(book);
    } catch (error) {
      if (mounted) context.message(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // --- UI Builders ---

  Widget _buildQuestionCard({
    required Notebook book,
    required StudyRecord document,
    required StudyRecord question,
    required AppPalette palette,
    required int colour,
  }) {
    final chapterName =
        book.records[question['chapter']]?['name'] ?? 'Unassigned chapter';
    final isFinal = document['final'] == true;

    return Card(
      color: palette.folder(colour),
      child: ExpansionTile(
        iconColor: palette.folderAccent(colour),
        collapsedIconColor: palette.folderAccent(colour),
        textColor: palette.text,
        collapsedTextColor: palette.text,
        title: Text(question['prompt']),
        subtitle: Text(
          '$chapterName • ${question['topic'] ?? ''} • ${question['difficulty'] ?? 'Manual'}',
        ),
        childrenPadding: const EdgeInsets.all(16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(question['answer']),
          if (!isFinal)
            CheckboxListTile(
              value: question['include'] != false,
              onChanged: _busy
                  ? null
                  : (value) => _toggleInclude(book, question, value),
              title: const Text('Include in Revision'),
              subtitle: Text(
                question['include'] == false
                    ? 'Held for correction'
                    : 'Included when you finalise this set',
              ),
            ),
          if (question['evidence'] != null)
            Text(
              '\nSource • page ${question['page']}\n${question['evidence']}',
            ),
          TextButton(
            onPressed: () => context.open(
              QuestionEditor(subject: document['subject'], question: question),
            ),
            child: const Text('Edit or remove'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final document = book.records[widget.id];
    if (document == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Review Question Set')),
        body: const Center(
          child: Text('This question set is no longer available.'),
        ),
      );
    }

    final questions = book
        .rows('question')
        .where((question) => question['document'] == widget.id)
        .toList();
    final includedCount = questions
        .where((question) => question['include'] != false)
        .length;
    final hasSuggestedChapters = questions.any(
      (question) =>
          (question['suggestedChapter'] ?? '').toString().trim().isNotEmpty &&
          (question['chapter'] ?? '') == '',
    );

    final palette = AppPalette(
      Theme.of(context).brightness == Brightness.dark,
      colorFriendly: book.colorFriendlyPalette,
    );
    final colour = subjectColour(book.records[document['subject']]);

    return Scaffold(
      appBar: AppBar(title: const Text('Review Question Set')),
      body: PageBody([
        TitleLine(document['name']),
        Text(
          '${questions.length} questions • ${document['final'] == true ? 'Ready for revision' : 'Draft'}',
        ),
        OutlinedButton.icon(
          onPressed: () => context.open(
            QuestionEditor(
              subject: document['subject'],
              document: widget.id,
              chapter: document['chapter'],
            ),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Add a question'),
        ),
        if (hasSuggestedChapters)
          OutlinedButton(
            onPressed: _busy
                ? null
                : () => _applySuggestedChapters(book, document, questions),
            child: const Text('Review suggested chapter grouping'),
          ),
        for (final question in questions)
          _buildQuestionCard(
            book: book,
            document: document,
            question: question,
            palette: palette,
            colour: colour,
          ),
        if (document['final'] != true)
          FilledButton(
            onPressed: _busy || includedCount == 0
                ? null
                : () => _finaliseSet(book, document, questions, includedCount),
            child: Text(_busy ? 'Finalising…' : 'Finalise for revision'),
          ),
      ]),
    );
  }
}
