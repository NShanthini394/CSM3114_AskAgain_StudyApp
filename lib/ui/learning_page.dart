import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/notebook.dart';
import '../data/practice_session.dart';
import '../data/study_content.dart';
import '../data/subject_styles.dart';
import '../services/reminders.dart';
import 'app_palette.dart';
import 'common.dart';
import 'comparison_landscape_page.dart';
import 'note_attached_image.dart';

/// Flashcard-style active recall session for a subject, chapter, or explicit [questionIds].
class LearningPage extends StatefulWidget {
  const LearningPage({super.key, this.subject, this.chapter, this.questionIds})
    : assert(subject != null || questionIds != null);

  final String? subject;
  final String? chapter;
  final Set<String>? questionIds;

  @override
  State<LearningPage> createState() => _LearningPageState();
}

class _LearningPageState extends State<LearningPage>
    with SingleTickerProviderStateMixin {
  // --- Static Constants ---

  static const _recallChoices = [
    'Fully remembered',
    'Partially remembered',
    "Didn't remember",
  ];

  // --- Fields & Controllers ---

  late final _cards = scopedQuestions(
    context.book.questions,
    widget.subject,
    widget.chapter,
    questionIds: widget.questionIds,
  );
  late final _flipController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  );
  final _sessionId = newId();
  final _ratingCounts = [0, 0, 0];

  int _completedCount = 0;
  bool _isSaving = false;
  String _errorMessage = '';

  // --- Lifecycle ---

  @override
  void dispose() {
    _flipController.dispose();
    super.dispose();
  }

  // --- Actions ---

  Future<void> _recordRecall(int choice) async {
    if (_isSaving || _flipController.isAnimating || _flipController.value < 1) {
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = '';
    });

    try {
      await context.book.rate(
        _cards[_completedCount],
        recallRating(choice),
        '',
        'Self-rated recall',
        session: _sessionId,
        activity: 'recall',
      );
      if (!mounted) return;
      setState(() {
        _ratingCounts[choice]++;
        _completedCount++;
        _flipController.reset();
      });
      // Notification failures must not cause a second write of the same review.
      try {
        await Reminders.refresh(context.book);
      } catch (_) {}
    } catch (error) {
      if (mounted) setState(() => _errorMessage = error.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSourceSheet(String label, String excerpt) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(sheetContext).height * .5,
                ),
                child: SingleChildScrollView(child: SelectableText(excerpt)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- Helpers ---

  String _resolveSourceLabel(Map<String, dynamic> question) {
    final document = context.book.records[question['document']];
    final sourceName = question['sourceName']?.toString() ?? '';
    final isPdf =
        document?['sourceType'] == 'pdf' ||
        (question['_noteDerived'] == true &&
            sourceName.toLowerCase().endsWith('.pdf')) ||
        (document?['sourceType'] == null &&
            (document?['name']?.toString().toLowerCase().endsWith('.pdf') ??
                false));

    if (isPdf && question['page'] is int) {
      return 'Source: PDF page ${question['page']}';
    }
    if (question['_noteDerived'] == true) {
      return 'Source: ${sourceName.isEmpty ? 'Study notes' : sourceName}';
    }
    return 'Source: Pasted notes';
  }

  // --- UI Builders ---

  Widget _buildComparisonTable(List<dynamic> rows, List<String> sides) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        dataRowMinHeight: 56,
        dataRowMaxHeight: double.infinity,
        columns: [
          const DataColumn(label: Text('Feature')),
          for (final side in sides) DataColumn(label: Text(side)),
        ],
        rows: [
          for (final row in rows.whereType<Map>())
            DataRow(
              cells: [
                DataCell(Text(row['feature']?.toString() ?? '')),
                for (final side in sides)
                  DataCell(
                    SizedBox(
                      width: 220,
                      child: Text(
                        (row['values'] as Map?)?[side]?.toString() ?? '—',
                        softWrap: true,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildCardControls(
    Map<String, dynamic> question,
    List<dynamic> comparisonRows, {
    required bool isBack,
  }) {
    final controlsDisabled = _isSaving || _flipController.isAnimating;

    if (!isBack) {
      return FilledButton(
        onPressed: controlsDisabled ? null : () => _flipController.forward(),
        child: const Text('Show answer'),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      alignment: WrapAlignment.center,
      children: [
        if (comparisonRows.isNotEmpty)
          OutlinedButton.icon(
            onPressed: controlsDisabled
                ? null
                : () => context.open<void>(
                    ComparisonLandscapePage(question: question),
                  ),
            icon: const Icon(Icons.screen_rotation_outlined),
            label: const Text('View table in landscape'),
          ),
        for (final entry in _recallChoices.indexed)
          OutlinedButton(
            onPressed: controlsDisabled ? null : () => _recordRecall(entry.$1),
            child: Text(entry.$2),
          ),
      ],
    );
  }

  Widget _buildCardSide({required bool isBack, required bool isCompact}) {
    final question = _cards[_completedCount];
    final evidence = question['evidence'];
    final sourceLabel = _resolveSourceLabel(question);
    final content =
        (isBack
                ? question['answer']
                : question['studyPrompt'] ?? question['prompt'])
            as String;
    final isCentred =
        content.length <= 180 &&
        !content.contains('\n') &&
        !(isBack && question['mode'] == 'Programming');
    final textWidget = SelectableText(
      content,
      textAlign: isCentred ? TextAlign.center : TextAlign.start,
      style: isBack
          ? Theme.of(context).textTheme.titleLarge
          : Theme.of(context).textTheme.headlineSmall,
    );

    final comparisonRows = question['comparisonRows'] as List? ?? const [];
    final comparisonSides = (question['comparisonSides'] as List? ?? const [])
        .cast<String>();
    final cardContent = isBack && comparisonRows.isNotEmpty
        ? _buildComparisonTable(comparisonRows, comparisonSides)
        : textWidget;

    final hasAttachedImage =
        isBack &&
        question['_noteDerived'] == true &&
        (question['imagePath'] != null || question['imageData'] != null);

    final scrollableBody = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        cardContent,
        if (hasAttachedImage) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: isCompact ? 140 : 180,
            child: NoteAttachedImage(
              path: question['imagePath']?.toString(),
              data: question['imageData']?.toString(),
            ),
          ),
        ],
        if (isBack && evidence is String && evidence.trim().isNotEmpty)
          TextButton.icon(
            onPressed: () => _showSourceSheet(sourceLabel, evidence),
            icon: const Icon(Icons.menu_book_outlined),
            label: Text(sourceLabel),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: isCompact ? MainAxisSize.min : MainAxisSize.max,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isCompact)
          scrollableBody
        else
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Align(
                    alignment: Alignment.center,
                    child: SizedBox(
                      width: double.infinity,
                      child: scrollableBody,
                    ),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 20),
        _buildCardControls(question, comparisonRows, isBack: isBack),
      ],
    );
  }

  Widget _buildProgressHeader(Color progressColor) {
    return Row(
      children: [
        Expanded(
          child: LinearProgressIndicator(
            value: recallCompletion(_completedCount, _cards.length),
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            color: progressColor,
            backgroundColor: progressColor.withValues(alpha: .2),
          ),
        ),
        const SizedBox(width: 16),
        Text('$_completedCount/${_cards.length} reviewed'),
      ],
    );
  }

  Widget _buildCompletedState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _cards.isEmpty ? 'No Questions to Learn' : 'Session Complete',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          if (_cards.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              '${_ratingCounts[0]} fully remembered\n'
              '${_ratingCounts[1]} partially remembered\n'
              '${_ratingCounts[2]} not remembered',
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Widget _buildFlipCard(AppPalette palette, Color accentColor) {
    return AnimatedBuilder(
      animation: _flipController,
      builder: (context, child) {
        final isBack = _flipController.value >= .5;
        final angle = _flipController.value * math.pi;

        // Apply 3D perspective flip, counter-rotating the back face so text stays readable.
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .001)
            ..rotateY(angle),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()..rotateY(isBack ? math.pi : 0),
            child: Card(
              margin: EdgeInsets.zero,
              color: palette.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: accentColor.withValues(alpha: .45),
                  width: 1.5,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxHeight < 460) {
                      return SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: _buildCardSide(
                            isBack: isBack,
                            isCompact: true,
                          ),
                        ),
                      );
                    }
                    return _buildCardSide(isBack: isBack, isCompact: false);
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFinished = _completedCount >= _cards.length;
    final book = context.book;
    final theme = Theme.of(context);
    final palette = AppPalette(
      theme.brightness == Brightness.dark,
      colorFriendly: book.colorFriendlyPalette,
    );
    final currentSubjectId = _cards.isEmpty
        ? widget.subject
        : _cards[_completedCount < _cards.length
                  ? _completedCount
                  : _cards.length - 1]['subject']
              as String?;
    final progressColor = currentSubjectId == null
        ? theme.colorScheme.primary
        : palette.folderAccent(subjectColour(book.records[currentSubjectId]));

    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Learn & Recall')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _buildProgressHeader(progressColor),
                const SizedBox(height: 20),
                if (_errorMessage.isNotEmpty)
                  Text(
                    _errorMessage,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                Expanded(
                  child: isFinished
                      ? _buildCompletedState(context)
                      : _buildFlipCard(palette, progressColor),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
