import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/practice_session.dart';
import '../data/study_content.dart';
import '../data/subject_styles.dart';
import 'app_palette.dart';
import 'common.dart';
import 'revision_page.dart';

/// Lets learners choose a practice mode (written, fill-in-the-blanks, or
/// matching) for a subject, chapter, custom question set, or daily due queue.
class PracticePage extends StatefulWidget {
  const PracticePage({
    super.key,
    this.subject,
    this.chapter,
    this.questionIds,
    this.dueOnly = false,
  }) : assert(dueOnly || subject != null || questionIds != null);

  final String? subject;
  final String? chapter;
  final Set<String>? questionIds;
  final bool dueOnly;

  @override
  State<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends State<PracticePage> {
  static const _practiceModes = <String, IconData>{
    'Written / problem solving': Icons.edit_note,
    'Fill in the blanks': Icons.space_bar,
    'Matching': Icons.compare_arrows,
  };

  bool _opening = false;
  String _error = '';

  // --- Actions ---

  Future<void> _startSession(String mode) async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _error = '';
    });

    try {
      final book = context.book;
      final sourceQuestions = scopedQuestions(
        widget.dueOnly ? book.due : book.questions,
        widget.subject,
        widget.chapter,
        questionIds: widget.questionIds,
      );

      final orderKey = _practiceOrderKey(mode);
      final savedOrder = book.prefs.getString(orderKey);
      final previousOrder = savedOrder == null
          ? null
          : List<String>.from(jsonDecode(savedOrder));

      final plan = buildPracticePlan(
        sourceQuestions,
        mode,
        previous: previousOrder,
      );

      if (widget.dueOnly && plan.questions.length > 1) {
        _prioritiseByExamAndRecall(book, sourceQuestions, plan.questions);
      }

      if (plan.questions.isEmpty) {
        setState(() {
          _error = sourceQuestions.isEmpty
              ? (widget.dueOnly
                    ? 'No questions are due for revision. You can practise any subject from its folder.'
                    : 'Add questions to this content first.')
              : plan.message;
        });
        return;
      }

      final includedIds = plan.questions
          .expand(
            (question) => question['_sourceIds'] as List? ?? [question['id']],
          )
          .map((id) => id.toString())
          .toList();
      await book.prefs.setString(orderKey, jsonEncode(includedIds));

      if (!mounted) return;
      final roundsSuffix = mode == 'Matching'
          ? ' across ${plan.questions.length} rounds'
          : '';
      final extraMessage = plan.message.isEmpty ? '' : ' ${plan.message}';

      await context.open(
        RevisionPage(
          subject: widget.subject,
          chapter: widget.chapter,
          initialQuestions: plan.questions,
          sessionNotice:
              '${plan.included} of ${plan.total} questions included$roundsSuffix.$extraMessage',
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  /// Builds the SharedPreferences key used to remember the previous question
  /// order so back-to-back sessions avoid repeating the exact same sequence.
  String _practiceOrderKey(String mode) {
    final scope = widget.dueOnly
        ? 'daily'
        : widget.questionIds == null
        ? '${widget.subject}-${widget.chapter ?? 'all'}'
        : 'attention-${(widget.questionIds!.toList()..sort()).join(',')}';
    return 'practice-order-$scope-$mode';
  }

  /// Orders daily due questions by nearest upcoming exam subject first,
  /// then by weakest recall rating, preserving original order as a tie-breaker.
  void _prioritiseByExamAndRecall(
    Notebook book,
    List<StudyRecord> sourceQuestions,
    List<StudyRecord> plannedQuestions,
  ) {
    final upcomingExams =
        book
            .rows('exam')
            .where((exam) => exam['date'].compareTo(today()) >= 0)
            .toList()
          ..sort((first, second) => first['date'].compareTo(second['date']));

    final subjectRank = <String, int>{};
    for (final exam in upcomingExams) {
      subjectRank.putIfAbsent(
        exam['subject'].toString(),
        () => subjectRank.length,
      );
    }

    final sourceById = {
      for (final question in sourceQuestions)
        question['id'].toString(): question,
    };

    int examRankFor(Map<String, dynamic> question) {
      final ids = question['_sourceIds'] as List? ?? [question['id']];
      return ids
          .map(
            (id) =>
                subjectRank[sourceById[id.toString()]?['subject']
                    ?.toString()] ??
                99999,
          )
          .fold<int>(99999, (best, value) => value < best ? value : best);
    }

    int weakestRatingFor(Map<String, dynamic> question) {
      final ids = question['_sourceIds'] as List? ?? [question['id']];
      return ids
          .map((id) => sourceById[id.toString()]?['rating'] as int? ?? 0)
          .fold<int>(4, (weakest, value) => value < weakest ? value : weakest);
    }

    final indexed = plannedQuestions.indexed.toList();
    indexed.sort((first, second) {
      final byExam = examRankFor(first.$2).compareTo(examRankFor(second.$2));
      if (byExam != 0) return byExam;
      final byRecall = weakestRatingFor(first.$2)
          .compareTo(weakestRatingFor(second.$2));
      return byRecall != 0 ? byRecall : first.$1.compareTo(second.$1);
    });

    plannedQuestions
      ..clear()
      ..addAll(indexed.map((entry) => entry.$2));
  }

  // --- UI Builders ---

  List<Widget> _buildDueHeader(int dueCount) => [
    TitleLine('$dueCount ${dueCount == 1 ? 'Question' : 'Questions'} Due'),
    Text(
      dueCount == 0
          ? 'Nothing is due right now. Open a subject folder to practise ahead.'
          : 'Choose how to practise today’s due questions.',
    ),
  ];

  Widget _buildModeButton({
    required String label,
    required IconData icon,
    required Color accent,
    required Color accentText,
    required bool enabled,
  }) => FilledButton.tonalIcon(
    onPressed: enabled ? () => _startSession(label) : null,
    icon: Icon(icon),
    style: FilledButton.styleFrom(
      backgroundColor: accent,
      foregroundColor: accentText,
    ),
    label: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(label),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final dueCount = book.due.length;
    final subjectId =
        widget.subject ??
        (widget.dueOnly && book.due.isNotEmpty
            ? book.due.first['subject'] as String?
            : null);

    final palette = AppPalette(
      Theme.of(context).brightness == Brightness.dark,
      colorFriendly: book.colorFriendlyPalette,
    );
    final accent = subjectId == null
        ? Theme.of(context).colorScheme.primary
        : palette.folderAccent(subjectColour(book.records[subjectId]));
    final accentText = accent.computeLuminance() > .45
        ? Colors.black
        : Colors.white;
    final canStart = !_opening && !(widget.dueOnly && dueCount == 0);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.dueOnly ? 'Choose Revision Mode' : 'Choose Practice',
        ),
      ),
      body: PageBody([
        if (widget.dueOnly) ..._buildDueHeader(dueCount),
        for (final entry in _practiceModes.entries)
          _buildModeButton(
            label: entry.key,
            icon: entry.value,
            accent: accent,
            accentText: accentText,
            enabled: canStart,
          ),
        if (_opening) const Center(child: CircularProgressIndicator()),
        if (_error.isNotEmpty)
          Text(
            _error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ]),
    );
  }
}
