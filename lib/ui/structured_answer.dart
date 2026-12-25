import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/answer_formats.dart';
import '../data/notebook.dart';
import '../data/study_content.dart';
import 'app_palette.dart';

/// Renders interactive inputs for structured revision questions:
/// either fill-in-the-blanks text fields or tap-to-pair matching boxes.
class StructuredAnswer extends StatefulWidget {
  const StructuredAnswer({
    super.key,
    required this.question,
    required this.revealed,
    required this.onChanged,
  });

  final Map<String, dynamic> question;
  final bool revealed;
  final void Function(String response, String feedback, bool complete)
  onChanged;

  @override
  State<StructuredAnswer> createState() => _StructuredAnswerState();
}

class _StructuredAnswerState extends State<StructuredAnswer> {
  late final _blankControllers = List.generate(
    (widget.question['blanks'] as List? ?? []).length,
    (_) => TextEditingController(),
  );
  late final _rightOrder = List.generate(
    (widget.question['pairs'] as List? ?? []).length,
    (index) => index,
  )..shuffle(Random());
  final _selection = PairSelection();

  // --- Lifecycle ---

  @override
  void dispose() {
    for (final controller in _blankControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  // --- Helpers ---

  void _notifyChanged() {
    if (responseFormat(widget.question) == 'Fill in the blanks') {
      final values = _blankControllers
          .map((controller) => controller.text)
          .toList();
      widget.onChanged(
        values.join('\n'),
        '${scoreBlanks(widget.question['blanks'], values)} of ${values.length} blanks correct.',
        values.every((value) => value.trim().isNotEmpty),
      );
      return;
    }

    final pairs = widget.question['pairs'] as List? ?? const [];
    widget.onChanged(
      _selection.matches.entries
          .map(
            (entry) =>
                '${pairs[entry.key]['left']} = ${pairs[entry.value]['right']}',
          )
          .join('\n'),
      '${scoreMatching(pairs, _selection.matches)} of ${pairs.length} matches correct.',
      _selection.matches.length == pairs.length,
    );
  }

  // --- UI Builders ---

  Widget _buildFillInTheBlanks() => Column(
    children: [
      for (var index = 0; index < _blankControllers.length; index++)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: _blankControllers[index],
            readOnly: widget.revealed,
            decoration: InputDecoration(labelText: 'Blank ${index + 1}'),
            onChanged: (_) => _notifyChanged(),
          ),
        ),
    ],
  );

  Widget _buildMatching() {
    final pairs = widget.question['pairs'] as List? ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Tap a question, then an answer. Tap a paired box to unpair it.',
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [
                  const Text(
                    'Questions',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  for (var index = 0; index < pairs.length; index++)
                    _buildMatchBox(
                      text: pairs[index]['left'],
                      pairIndex: index,
                      matched: _selection.matches.containsKey(index),
                      active: _selection.activeLeft == index,
                      onTap: () => _selection.tapLeft(index),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                children: [
                  const Text(
                    'Answers',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  for (final rightIndex in _rightOrder)
                    _buildRightOption(pairs, rightIndex),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRightOption(List pairs, int rightIndex) {
    final owners = _selection.matches.keys
        .where((leftIndex) => _selection.matches[leftIndex] == rightIndex)
        .toList();
    return _buildMatchBox(
      text: pairs[rightIndex]['right'],
      pairIndex: owners.isEmpty ? null : owners.first,
      matched: owners.isNotEmpty,
      active: false,
      onTap: () => _selection.tapRight(rightIndex),
    );
  }

  Widget _buildMatchBox({
    required String text,
    required int? pairIndex,
    required bool matched,
    required bool active,
    required VoidCallback onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    final palette = AppPalette(
      Theme.of(context).brightness == Brightness.dark,
      colorFriendly: context.watch<Notebook>().colorFriendlyPalette,
    );
    final accentColor = matched
        ? palette.matchPair(pairIndex!)
        : colors.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: active || matched,
        button: true,
        child: Material(
          color: matched
              ? accentColor.withValues(alpha: .16)
              : active
              ? colors.primaryContainer
              : colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: matched || active ? accentColor : colors.outlineVariant,
              width: active ? 2 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: widget.revealed
                ? null
                : () {
                    setState(onTap);
                    _notifyChanged();
                  },
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (matched)
                    Text(
                      'Pair ${pairIndex! + 1}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: colors.onSurface,
                      ),
                    ),
                  Text(text, softWrap: true),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      responseFormat(widget.question) == 'Fill in the blanks'
      ? _buildFillInTheBlanks()
      : _buildMatching();
}
