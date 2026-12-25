import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/visual_summary.dart';
import 'common.dart';
import 'comparison_landscape_page.dart';
import 'learning_page.dart';

/// Launches flashcard study for a [note], or presents a side-by-side comparison
/// table first when the note's style is `Compare`.
class NoteFlashcardsPage extends StatefulWidget {
  const NoteFlashcardsPage({super.key, required this.note});

  final Map<String, dynamic> note;

  @override
  State<NoteFlashcardsPage> createState() => _NoteFlashcardsPageState();
}

class _NoteFlashcardsPageState extends State<NoteFlashcardsPage> {
  // --- Getters ---

  bool get _isComparing => widget.note['style'] == 'Compare';

  // --- Helpers ---

  Map<String, Map<String, String>> _groupComparisons(
    List<VisualSummaryNode> points,
  ) {
    final comparisons = <String, Map<String, String>>{};
    for (final point in points) {
      final row = comparisons.putIfAbsent(point.label, () => {});
      final side = point.group.trim();
      if (side.isNotEmpty) {
        row[side] = row.containsKey(side)
            ? '${row[side]}; ${point.detail}'
            : point.detail;
      }
    }
    return comparisons;
  }

  // --- Actions ---

  Future<void> _openStudySession(Set<String> ids) async {
    if (!mounted) return;
    await context.open<void>(LearningPage(questionIds: ids));
  }

  void _openLandscapeComparison({
    required List<VisualSummaryNode> points,
    required List<String> sides,
    required Map<String, Map<String, String>> comparisons,
  }) {
    final hasMultiSides = sides.length >= 2;
    context.open<void>(
      ComparisonLandscapePage(
        question: {
          'comparisonSides': hasMultiSides
              ? sides
              : ['Idea', 'What the source says'],
          'comparisonRows': hasMultiSides
              ? [
                  for (final entry in comparisons.entries)
                    {'feature': entry.key, 'values': entry.value},
                ]
              : [
                  for (final point in points)
                    {
                      'feature': point.label,
                      'values': {
                        'Idea': point.group.isEmpty ? '—' : point.group,
                        'What the source says': point.detail,
                      },
                    },
                ],
        },
      ),
    );
  }

  // --- UI Builders ---

  Widget _buildComparisonTable({
    required List<VisualSummaryNode> points,
    required List<String> sides,
    required Map<String, Map<String, String>> comparisons,
  }) {
    final hasMultiSides = sides.length >= 2;

    return Card(
      child: SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            dataRowMinHeight: 56,
            dataRowMaxHeight: double.infinity,
            columns: hasMultiSides
                ? [
                    const DataColumn(label: Text('Feature')),
                    for (final side in sides) DataColumn(label: Text(side)),
                  ]
                : const [
                    DataColumn(label: Text('Feature')),
                    DataColumn(label: Text('Idea')),
                    DataColumn(label: Text('What the source says')),
                  ],
            rows: hasMultiSides
                ? [
                    for (final entry in comparisons.entries)
                      DataRow(
                        cells: [
                          DataCell(Text(entry.key)),
                          for (final side in sides)
                            DataCell(
                              SizedBox(
                                width: 190,
                                child: Text(
                                  entry.value[side] ?? '—',
                                  softWrap: true,
                                ),
                              ),
                            ),
                        ],
                      ),
                  ]
                : [
                    for (final point in points)
                      DataRow(
                        cells: [
                          DataCell(Text(point.label)),
                          DataCell(
                            Text(point.group.isEmpty ? '—' : point.group),
                          ),
                          DataCell(
                            SizedBox(
                              width: 260,
                              child: Text(point.detail, softWrap: true),
                            ),
                          ),
                        ],
                      ),
                  ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final questionIds = book
        .noteQuestionIds(widget.note['id']?.toString() ?? '')
        .toSet();

    if (!_isComparing) {
      return LearningPage(questionIds: questionIds);
    }

    final points = (widget.note['nodes'] as List? ?? const [])
        .whereType<Map>()
        .map(VisualSummaryNode.fromMap)
        .toList();
    final sides = points
        .map((point) => point.group.trim())
        .where((side) => side.isNotEmpty)
        .toSet()
        .toList();
    final comparisons = _groupComparisons(points);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.note['title']?.toString() ?? 'Compare ideas'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Comparison table',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: points.isEmpty
                    ? null
                    : () => _openLandscapeComparison(
                        points: points,
                        sides: sides,
                        comparisons: comparisons,
                      ),
                icon: const Icon(Icons.screen_rotation_outlined),
                label: const Text('View table in landscape'),
              ),
              Expanded(
                child: _buildComparisonTable(
                  points: points,
                  sides: sides,
                  comparisons: comparisons,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _openStudySession(questionIds),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Study these cards'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
