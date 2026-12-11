import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/practice_session.dart';
import '../data/study_content.dart';
import '../data/notebook.dart';
import '../data/subject_styles.dart';
import 'app_palette.dart';
import 'common.dart';
import 'revision_page.dart';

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
  State<PracticePage> createState() => _PracticeState();
}

class _PracticeState extends State<PracticePage> {
  bool opening = false;
  String error = '';
  Future<void> start(String mode) async {
    if (opening) return;
    setState(() {
      opening = true;
      error = '';
    });
    try {
      final book = context.book;
      final source = scopedQuestions(
        widget.dueOnly ? book.due : book.questions,
        widget.subject,
        widget.chapter,
        questionIds: widget.questionIds,
      );
      final scope = widget.dueOnly
          ? 'daily'
          : widget.questionIds == null
          ? '${widget.subject}-${widget.chapter ?? 'all'}'
          : 'attention-${(widget.questionIds!.toList()..sort()).join(',')}';
      final key = 'practice-order-$scope-$mode';
      final saved = book.prefs.getString(key);
      final previous = saved == null
          ? null
          : List<String>.from(jsonDecode(saved));
      final plan = buildPracticePlan(source, mode, previous: previous);
      if (widget.dueOnly && plan.questions.length > 1) {
        final exams = book.rows('exam')
            .where((e) => e['date'].compareTo(today()) >= 0)
            .toList()
          ..sort((a, b) => a['date'].compareTo(b['date']));
        final subjectRank = <String, int>{};
        for (final exam in exams) {
          subjectRank.putIfAbsent(exam['subject'].toString(), () => subjectRank.length);
        }
        final sourceById = {for (final q in source) q['id'].toString(): q};
        int rank(Map<String, dynamic> q) {
          final ids = q['_sourceIds'] as List? ?? [q['id']];
          return ids.map((id) => subjectRank[sourceById[id.toString()]?['subject']?.toString()] ?? 99999)
              .fold<int>(99999, (best, value) => value < best ? value : best);
        }
        int weakness(Map<String, dynamic> q) {
          final ids = q['_sourceIds'] as List? ?? [q['id']];
          return ids.map((id) => sourceById[id.toString()]?['rating'] as int? ?? 0)
              .fold<int>(4, (weakest, value) => value < weakest ? value : weakest);
        }
        final indexed = plan.questions.indexed.toList();
        indexed.sort((a, b) {
          final byExam = rank(a.$2).compareTo(rank(b.$2));
          if (byExam != 0) return byExam;
          final byRecall = weakness(a.$2).compareTo(weakness(b.$2));
          return byRecall != 0 ? byRecall : a.$1.compareTo(b.$1);
        });
        plan.questions
          ..clear()
          ..addAll(indexed.map((entry) => entry.$2));
      }
      if (plan.questions.isEmpty) {
        setState(
          () => error = source.isEmpty
              ? widget.dueOnly
                    ? 'No questions are due for revision. You can practise any subject from its folder.'
                    : 'Add questions to this content first.'
              : plan.message,
        );
        return;
      }
      final ids = plan.questions
          .expand((q) => q['_sourceIds'] as List? ?? [q['id']])
          .map((id) => id.toString())
          .toList();
      await book.prefs.setString(key, jsonEncode(ids));
      if (!mounted) return;
      await context.open(
        RevisionPage(
          subject: widget.subject,
          chapter: widget.chapter,
          initialQuestions: plan.questions,
          sessionNotice:
              '${plan.included} of ${plan.total} questions included${mode == 'Matching' ? ' across ${plan.questions.length} rounds' : ''}.${plan.message.isEmpty ? '' : ' ${plan.message}'}',
        ),
      );
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final dueCount = book.due.length;
    final subjectId = widget.subject ??
        (widget.dueOnly && book.due.isNotEmpty ? book.due.first['subject'] as String? : null);
    final palette = AppPalette(
      Theme.of(context).brightness == Brightness.dark,
      colorFriendly: book.colorFriendlyPalette,
    );
    final accent = subjectId == null
        ? Theme.of(context).colorScheme.primary
        : palette.folderAccent(subjectColour(book.records[subjectId]));
    final accentText = accent.computeLuminance() > .45 ? Colors.black : Colors.white;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.dueOnly ? 'Choose Revision Mode' : 'Choose Practice',
        ),
      ),
      body: PageBody([
        if (widget.dueOnly) ...[
          TitleLine(
            '$dueCount ${dueCount == 1 ? 'Question' : 'Questions'} Due',
          ),
          Text(
            dueCount == 0
                ? 'Nothing is due right now. Open a subject folder to practise ahead.'
                : 'Choose how to practise today’s due questions.',
          ),
        ],
        for (final entry in {
          'Written / problem solving': Icons.edit_note,
          'Fill in the blanks': Icons.space_bar,
          'Matching': Icons.compare_arrows,
        }.entries)
          FilledButton.tonalIcon(
            onPressed: opening || (widget.dueOnly && dueCount == 0)
                ? null
                : () => start(entry.key),
            icon: Icon(entry.value),
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: accentText,
            ),
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(entry.key),
            ),
          ),
        if (opening) const Center(child: CircularProgressIndicator()),
        if (error.isNotEmpty)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ]),
    );
  }
}
