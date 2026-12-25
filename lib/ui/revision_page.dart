import 'package:material_ui/material_ui.dart';

import '../data/answer_formats.dart';
import '../data/heading_case.dart';
import '../data/notebook.dart';
import '../data/practice_session.dart';
import '../data/study_rules.dart';
import '../data/subject_styles.dart';
import '../services/answer_feedback.dart';
import '../services/reminders.dart';
import 'app_palette.dart';
import 'common.dart';
import 'structured_answer.dart';

/// Interactive spaced-repetition revision session supporting written, numerical,
/// code, fill-in-the-blanks, and matching questions.
class RevisionPage extends StatefulWidget {
  const RevisionPage({
    super.key,
    this.subject,
    this.chapter,
    this.initialQuestions,
    this.sessionNotice,
  });

  final String? subject;
  final String? chapter;
  final List<StudyRecord>? initialQuestions;
  final String? sessionNotice;

  @override
  State<RevisionPage> createState() => _RevisionPageState();
}

class _RevisionPageState extends State<RevisionPage> {
  static const _mathSymbols = [
    '√',
    '²',
    'π',
    '×',
    '÷',
    '±',
    '^',
    '/',
    '=',
    '≠',
    '≤',
    '≥',
    '(',
    ')',
  ];

  static const _defaultUnits = ['m', 'cm', 'cm²', 's', 'kg', '%'];

  late List<StudyRecord> _queue;
  int _index = 0;
  bool _revealed = false;
  bool _saving = false;
  bool _checking = false;
  bool _structuredComplete = false;
  String _mistake = '';
  String _result = '';
  String _filter = 'Daily';
  String _structuredFeedback = '';
  String _aiFeedback = '';

  final _sessionId = newId();
  final _includedPoints = <int>{};
  final _answerController = TextEditingController();
  final _unitController = TextEditingController();
  final _workingController = TextEditingController();

  // --- Lifecycle ---

  @override
  void initState() {
    super.initState();
    _filter = widget.subject == null ? 'Daily' : 'Subject';
    _loadQueue();
  }

  @override
  void dispose() {
    _answerController.dispose();
    _unitController.dispose();
    _workingController.dispose();
    super.dispose();
  }

  // --- Queue & Session Actions ---

  void _loadQueue() {
    final book = context.book;
    final source =
        widget.initialQuestions ??
        (_filter == 'Daily' ? book.due : book.questions);

    _queue = source
        .where(
          (question) =>
              (widget.subject == null ||
                  question['subject'] == widget.subject) &&
              (widget.chapter == null ||
                  (question['chapter'] ?? '') == widget.chapter) &&
              (_filter != 'Weak' || (question['rating'] ?? 4) < 2),
        )
        .toList();

    final upcomingExams =
        book
            .rows('exam')
            .where((exam) => exam['date'].compareTo(today()) >= 0)
            .toList()
          ..sort((first, second) => first['date'].compareTo(second['date']));

    int examPriority(StudyRecord question) {
      final position = upcomingExams.indexWhere(
        (exam) => exam['subject'] == question['subject'],
      );
      return position < 0 ? 99999 : position;
    }

    if (widget.initialQuestions == null) {
      _queue = shuffledContent(_queue);
    }
    if (widget.initialQuestions == null && widget.subject == null) {
      _queue.sort((first, second) {
        final byExam = examPriority(first).compareTo(examPriority(second));
        return byExam != 0
            ? byExam
            : (first['rating'] as int? ?? -1).compareTo(second['rating'] ?? -1);
      });
    }
    if (_filter == 'Quick') {
      _queue = _queue.take(5).toList();
    }
    _index = 0;
  }

  void _selectFilter(String selectedFilter) {
    setState(() {
      _filter = selectedFilter;
      _loadQueue();
      _answerController.clear();
      _workingController.clear();
      _unitController.clear();
      _structuredComplete = false;
      _structuredFeedback = '';
    });
  }

  void _insertMathSymbol(String symbol) {
    final position = _workingController.selection.isValid
        ? _workingController.selection.start
        : _workingController.text.length;
    _workingController.value = TextEditingValue(
      text: _workingController.text.replaceRange(position, position, symbol),
      selection: TextSelection.collapsed(offset: position + symbol.length),
    );
  }

  void _submitAnswer(StudyRecord question, bool isStructured) {
    final isEmpty = isStructured
        ? !_structuredComplete
        : _answerController.text.trim().isEmpty;
    if (isEmpty) {
      context.message('Enter your answer or choose “I can’t recall”.');
      return;
    }
    _reveal(question);
  }

  void _reveal(StudyRecord question) {
    final targetValue = double.tryParse(question['numeric']?.toString() ?? '');
    final format = responseFormat(question);
    _result = '';

    if (format == 'Fill in the blanks' || format == 'Matching') {
      _result = _structuredFeedback;
    }
    if (targetValue != null && format == 'Numerical answer') {
      final tolerance =
          double.tryParse(question['tolerance']?.toString() ?? '') ?? 0;
      final isCorrect = matchesNumericAnswer(
        _answerController.text,
        targetValue,
        tolerance,
        _unitController.text,
        question['unit'] ?? '',
      );
      _result = isCorrect
          ? 'Value and unit match.'
          : 'Compare your value, rounding and unit.';
    }

    setState(() => _revealed = true);
  }

  Future<void> _checkWithAi(StudyRecord question) async {
    if (_answerController.text.trim().isEmpty) {
      context.message('Write an answer before requesting feedback.');
      return;
    }
    final book = context.book;
    if (!book.cloud) {
      context.message(
        'Connect Firebase to use optional AI feedback. You can compare with the solution now.',
      );
      return;
    }
    final confirmed = await confirm(
      context,
      'Check your answer?',
      'Send your answer and the saved solution to Gemini for feedback? This uses an additional AI request.',
    );
    if (!confirmed || !mounted) return;

    setState(() => _checking = true);
    try {
      final feedback = await AnswerFeedback.check(
        book,
        question,
        _answerController.text,
      );
      if (mounted) setState(() => _aiFeedback = feedback);
    } catch (error) {
      if (mounted) context.message(AnswerFeedback.failureMessage(error));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _advance(StudyRecord question, int rating) async {
    final book = context.book;
    setState(() => _saving = true);
    try {
      await book.rate(
        question,
        rating,
        _mistake,
        _answerController.text,
        session: _sessionId,
      );
      await Reminders.refresh(book);
      if (!mounted) return;
      setState(() {
        _index++;
        _answerController.clear();
        _unitController.clear();
        _workingController.clear();
        _mistake = '';
        _revealed = false;
        _structuredFeedback = '';
        _structuredComplete = false;
        _aiFeedback = '';
        _includedPoints.clear();
      });
    } catch (error) {
      if (mounted) context.message(error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // --- UI Builders ---

  Widget _buildFilterChips() {
    final filters = {
      widget.subject == null ? 'Daily' : 'Subject',
      'Weak',
      'Quick',
    };
    return Wrap(
      spacing: 6,
      children: [
        for (final filterOption in filters)
          ChoiceChip(
            label: Text(filterOption),
            selected: _filter == filterOption,
            onSelected: (_) => _selectFilter(filterOption),
          ),
      ],
    );
  }

  List<Widget> _buildEmptyOrCompleteState() => [
    TitleLine(_index == 0 ? 'No Questions in This Queue' : 'Session Complete'),
    Text(
      _index == 0
          ? 'Finalise a question set or select another revision mode.'
          : 'You reviewed $_index questions. Your next reviews are scheduled.',
    ),
    FilledButton(
      onPressed: () => Navigator.pop(context),
      child: const Text('Done'),
    ),
  ];

  List<Widget> _buildMathWorkingSection() => [
    if (!_revealed) const Text('Solve on paper, or write your steps here.'),
    TextField(
      controller: _workingController,
      readOnly: _revealed,
      maxLines: 3,
      decoration: const InputDecoration(labelText: 'Working (optional)'),
    ),
    if (!_revealed)
      Wrap(
        spacing: 4,
        children: [
          for (final symbol in _mathSymbols)
            ActionChip(
              label: Text(symbol),
              onPressed: () => _insertMathSymbol(symbol),
            ),
        ],
      ),
  ];

  Widget _buildAnswerInput(StudyRecord question, bool isMath, bool isCode) =>
      TextField(
        controller: _answerController,
        readOnly: _revealed,
        style: isCode ? const TextStyle(fontFamily: 'monospace') : null,
        maxLines: isMath && question['numeric'] != null ? 1 : 5,
        keyboardType: isMath && question['numeric'] != null
            ? const TextInputType.numberWithOptions(signed: true, decimal: true)
            : TextInputType.multiline,
        decoration: InputDecoration(
          labelText: isCode
              ? 'Your code'
              : isMath
              ? 'Final answer or interpretation'
              : 'Your answer',
        ),
      );

  Widget _buildUnitSelector(StudyRecord question) {
    final unitOptions = {..._defaultUnits, question['unit'] as String}.toList()
      ..sort();
    return DropdownButtonFormField<String>(
      key: ValueKey('unit-$_index-$_filter'),
      items: [
        for (final unitOption in unitOptions)
          DropdownMenuItem(value: unitOption, child: Text(unitOption)),
      ],
      onChanged: _revealed
          ? null
          : (selected) => _unitController.text = selected ?? '',
      decoration: const InputDecoration(labelText: 'Unit'),
    );
  }

  Widget _buildExpectedAnswerCard({
    required BuildContext context,
    required StudyRecord question,
    required Color accent,
    required Color accentText,
    required bool isCode,
  }) {
    final answerStyle =
        (isCode
                ? const TextStyle(fontFamily: 'monospace')
                : Theme.of(context).textTheme.bodyLarge)
            ?.copyWith(color: accentText, fontWeight: FontWeight.w600);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: accent,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent, width: 1.5),
      ),
      child: responseFormat(question) == 'Fill in the blanks'
          ? _buildHighlightedBlankAnswer(question, answerStyle, accentText)
          : SelectableText(question['answer'], style: answerStyle),
    );
  }

  Widget _buildHighlightedBlankAnswer(
    StudyRecord question,
    TextStyle? answerStyle,
    Color accentText,
  ) {
    final answerText = question['answer'] as String;
    final ranges =
        (question['_blankAnswerRanges'] as List? ?? const [])
            .whereType<List>()
            .where(
              (range) =>
                  range.length >= 2 && range[0] is int && range[1] is int,
            )
            .map((range) => (range[0] as int, range[1] as int))
            .where(
              (range) =>
                  range.$1 >= 0 &&
                  range.$1 <= range.$2 &&
                  range.$2 <= answerText.length,
            )
            .toList()
          ..sort((first, second) => first.$1.compareTo(second.$1));

    final spans = <TextSpan>[];
    var cursor = 0;
    for (final range in ranges) {
      if (range.$1 < cursor) continue;
      if (range.$1 > cursor) {
        spans.add(TextSpan(text: answerText.substring(cursor, range.$1)));
      }
      spans.add(
        TextSpan(
          text: answerText.substring(range.$1, range.$2),
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: accentText,
            backgroundColor: accentText.withValues(alpha: .22),
          ),
        ),
      );
      cursor = range.$2;
    }
    if (cursor < answerText.length) {
      spans.add(TextSpan(text: answerText.substring(cursor)));
    }

    return SelectableText.rich(TextSpan(style: answerStyle, children: spans));
  }

  List<Widget> _buildCheckpointsAndAi(StudyRecord question) {
    final checkpoints = (question['answer'] as String)
        .split(RegExp(r'\n+|[.!?]\s+'))
        .where((segment) => segment.trim().isNotEmpty)
        .take(8)
        .indexed;

    return [
      ExpansionTile(
        title: const Text('Answer Checkpoints'),
        subtitle: const Text('Tick the points your answer included.'),
        children: [
          for (final point in checkpoints)
            CheckboxListTile(
              value: _includedPoints.contains(point.$1),
              title: Text(point.$2.trim()),
              onChanged: (checked) => setState(() {
                if (checked == true) {
                  _includedPoints.add(point.$1);
                } else {
                  _includedPoints.remove(point.$1);
                }
              }),
            ),
        ],
      ),
      OutlinedButton(
        onPressed: _checking ? null : () => _checkWithAi(question),
        child: Text(_checking ? 'Checking…' : 'Check my answer with AI'),
      ),
      if (_aiFeedback.isNotEmpty) Text(_aiFeedback),
    ];
  }

  Widget _buildDifficultyDropdown(bool isMath, bool isCode) {
    final difficulties = {
      'Forgot',
      'Confused concepts',
      if (isMath) ...[
        'Wrong formula',
        'Calculation error',
        'Incorrect unit',
        'Wrong interpretation',
      ],
      if (isCode) ...['Syntax error', 'Logical error', 'Incorrect output'],
    };

    return DropdownButtonFormField<String>(
      key: ValueKey(_index),
      decoration: const InputDecoration(
        labelText: 'What Was Difficult? (Optional)',
      ),
      items: [
        for (final item in difficulties)
          DropdownMenuItem(value: item, child: Text(headingCase(item))),
      ],
      onChanged: (value) => _mistake = value ?? '',
    );
  }

  Widget _buildRatingButtons(StudyRecord question) => Wrap(
    spacing: 8,
    children: [
      for (int ratingIndex = 0; ratingIndex < ratings.length; ratingIndex++)
        OutlinedButton(
          onPressed: _saving || _checking
              ? null
              : () => _advance(question, ratingIndex),
          child: Text(ratings[ratingIndex]),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final question = _index < _queue.length ? _queue[_index] : null;
    final book = context.book;
    final palette = AppPalette(
      Theme.of(context).brightness == Brightness.dark,
      colorFriendly: book.colorFriendlyPalette,
    );
    final subjectId = question?['subject'] as String?;
    final accent = subjectId == null
        ? Theme.of(context).colorScheme.primary
        : palette.folderAccent(subjectColour(book.records[subjectId]));
    final accentText = accent.computeLuminance() > .45
        ? Colors.black
        : Colors.white;

    final mode = question?['mode'];
    final isMath =
        mode == 'Statistics' ||
        mode == 'Calculation' ||
        (question != null && responseFormat(question) == 'Numerical answer');
    final isCode =
        question != null && responseFormat(question) == 'Code answer';
    final isStructured =
        question != null &&
        const [
          'Fill in the blanks',
          'Matching',
        ].contains(responseFormat(question));

    return Scaffold(
      appBar: AppBar(title: const Text('Revision')),
      body: PageBody([
        if (widget.sessionNotice != null) Text(widget.sessionNotice!),
        if (_index == 0 && !_revealed && widget.initialQuestions == null)
          _buildFilterChips(),
        if (question == null)
          ..._buildEmptyOrCompleteState()
        else ...[
          Text(
            'Question ${_index + 1} of ${_queue.length} • ${responseFormat(question)}',
          ),
          LinearProgressIndicator(
            value: _index / _queue.length,
            color: accent,
            backgroundColor: accent.withValues(alpha: .2),
          ),
          TitleLine(question['prompt']),
          if (isMath &&
              !isStructured &&
              (!_revealed || _workingController.text.trim().isNotEmpty))
            ..._buildMathWorkingSection(),
          if (isStructured)
            StructuredAnswer(
              key: ValueKey('${question['id']}-$_filter'),
              question: question,
              revealed: _revealed,
              onChanged: (response, feedback, complete) {
                _answerController.text = response;
                _structuredFeedback = feedback;
                _structuredComplete = complete;
              },
            )
          else
            _buildAnswerInput(question, isMath, isCode),
          if (!isStructured && isMath && (question['unit'] ?? '') != '')
            _buildUnitSelector(question),
          if (!_revealed) ...[
            FilledButton(
              onPressed: () => _submitAnswer(question, isStructured),
              child: const Text('Submit answer'),
            ),
            TextButton(
              onPressed: () => _reveal(question),
              child: const Text('I can’t recall'),
            ),
          ] else ...[
            const TitleLine('Expected Answer'),
            _buildExpectedAnswerCard(
              context: context,
              question: question,
              accent: accent,
              accentText: accentText,
              isCode: isCode,
            ),
            if (_result.isNotEmpty) Text(_result),
            if (!isStructured && !isMath && !isCode)
              ..._buildCheckpointsAndAi(question),
            if (question['evidence'] != null)
              ExpansionTile(
                title: Text('Source • Page ${question['page']}'),
                children: [Text(question['evidence'])],
              ),
            _buildDifficultyDropdown(isMath, isCode),
            const Text('How well did you recall it?'),
            _buildRatingButtons(question),
          ],
        ],
      ]),
    );
  }
}
