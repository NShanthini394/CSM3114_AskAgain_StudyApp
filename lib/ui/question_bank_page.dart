import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/study_content.dart';
import 'chapter_selector.dart';
import 'common.dart';
import 'learning_page.dart';
import 'question_editor.dart';

/// Displays searchable, filterable questions for a subject or chapter and
/// supports bulk moving selected questions between chapters.
class QuestionBankPage extends StatefulWidget {
  const QuestionBankPage({super.key, required this.subject, this.chapter});

  final String subject;
  final String? chapter;

  @override
  State<QuestionBankPage> createState() => _QuestionBankPageState();
}

class _QuestionBankPageState extends State<QuestionBankPage> {
  static const _difficultyFilters = [
    'All',
    'Easy',
    'Medium',
    'Hard',
    'Weak',
    'Mastered',
  ];

  String _searchQuery = '';
  String _selectedDifficulty = 'All';
  String _selectedTopic = 'All';
  final _selectedIds = <String>{};
  bool _moving = false;

  // --- Actions ---

  Future<void> _moveSelectedToChapter(
    Notebook book,
    Set<String> visibleSelected,
  ) async {
    var destination = '';
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Move to Chapter'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ChapterSelector(
                subject: widget.subject,
                value: destination,
                onChanged: (value) => setDialogState(() => destination = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, destination),
              child: const Text('Move'),
            ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;

    setState(() => _moving = true);
    try {
      await book.change([
        for (final id in visibleSelected)
          if (book.records[id] != null)
            {...book.records[id]!, 'chapter': chosen},
      ], []);
      if (mounted) {
        setState(() => _selectedIds.removeAll(visibleSelected));
      }
    } catch (error) {
      if (mounted) context.message(error);
    } finally {
      if (mounted) setState(() => _moving = false);
    }
  }

  bool _matchesFilters(StudyRecord question, String activeTopic) {
    final searchableText = '${question['prompt']} ${question['topic']}'
        .toLowerCase();
    if (!searchableText.contains(_searchQuery)) return false;
    if (activeTopic != 'All' && question['topic'] != activeTopic) return false;
    return _selectedDifficulty == 'All' ||
        question['difficulty'] == _selectedDifficulty ||
        (_selectedDifficulty == 'Weak' && (question['rating'] ?? 4) < 2) ||
        (_selectedDifficulty == 'Mastered' && question['rating'] == 3);
  }

  // --- UI Builders ---

  List<Widget> _buildFilters(Set<String> topics, String activeTopic) => [
    TextField(
      decoration: const InputDecoration(
        labelText: 'Search questions',
        prefixIcon: Icon(Icons.search),
      ),
      onChanged: (value) =>
          setState(() => _searchQuery = value.trim().toLowerCase()),
    ),
    DropdownButtonFormField<String>(
      key: ValueKey('$activeTopic:${topics.join('|')}'),
      isExpanded: true,
      initialValue: activeTopic,
      decoration: const InputDecoration(labelText: 'Topic'),
      items: [
        for (final topic in topics)
          DropdownMenuItem(
            value: topic,
            child: Text(topic, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (value) => setState(() => _selectedTopic = value!),
    ),
    DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: _selectedDifficulty,
      decoration: const InputDecoration(labelText: 'Difficulty or progress'),
      items: [
        for (final filter in _difficultyFilters)
          DropdownMenuItem(
            value: filter,
            child: Text(filter, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (value) => setState(() => _selectedDifficulty = value!),
    ),
  ];

  Widget _buildQuestionCard(StudyRecord question) => Card(
    child: ListTile(
      leading: Checkbox(
        value: _selectedIds.contains(question['id']),
        onChanged: (checked) => setState(() {
          if (checked == true) {
            _selectedIds.add(question['id']);
          } else {
            _selectedIds.remove(question['id']);
          }
        }),
      ),
      title: Text(question['prompt']),
      subtitle: Text(
        '${question['topic'] ?? 'General'} • ${question['difficulty'] ?? 'Medium'}',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.open(
        QuestionEditor(subject: widget.subject, question: question),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final questions = scopedQuestions(
      book.questions,
      widget.subject,
      widget.chapter,
    ).where((question) => question['_noteDerived'] != true).toList();

    final topics = {
      'All',
      ...questions
          .map((question) => question['topic']?.toString() ?? '')
          .where((topic) => topic.isNotEmpty),
    };
    final activeTopic = topics.contains(_selectedTopic)
        ? _selectedTopic
        : 'All';
    final filteredQuestions = questions
        .where((question) => _matchesFilters(question, activeTopic))
        .toList();

    final visibleIds = filteredQuestions
        .map((question) => question['id'] as String)
        .toSet();
    final visibleSelected = _selectedIds.intersection(visibleIds);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${book.records[widget.subject]?['name'] ?? 'Subject'} Questions',
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add question',
        onPressed: () => context.open(
          QuestionEditor(subject: widget.subject, chapter: widget.chapter),
        ),
        child: const Icon(Icons.add),
      ),
      body: PageBody([
        OutlinedButton.icon(
          onPressed: () => context.open(
            LearningPage(subject: widget.subject, chapter: widget.chapter),
          ),
          icon: const Icon(Icons.menu_book_outlined),
          label: const Text('Read & Learn'),
        ),
        if (visibleSelected.isNotEmpty)
          FilledButton(
            onPressed: _moving
                ? null
                : () => _moveSelectedToChapter(book, visibleSelected),
            child: Text(
              _moving
                  ? 'Moving…'
                  : 'Move ${visibleSelected.length} selected to chapter',
            ),
          ),
        ..._buildFilters(topics, activeTopic),
        Text(
          filteredQuestions.length == questions.length
              ? '${questions.length} questions ready for revision'
              : 'Showing ${filteredQuestions.length} of ${questions.length} questions',
        ),
        for (final question in filteredQuestions) _buildQuestionCard(question),
        if (questions.isEmpty)
          const Text('Write a question or finalise a generated set to begin.')
        else if (filteredQuestions.isEmpty)
          const Text('No questions match your current search or filters.'),
      ]),
    );
  }
}
