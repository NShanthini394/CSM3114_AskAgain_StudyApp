import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/visual_summary.dart';
import 'common.dart';
import 'comparison_landscape_page.dart';
import 'learning_page.dart';

class NoteFlashcardsPage extends StatefulWidget {
  const NoteFlashcardsPage({super.key, required this.note});
  final Map<String, dynamic> note;

  @override
  State<NoteFlashcardsPage> createState() => _NoteFlashcardsPageState();
}

class _NoteFlashcardsPageState extends State<NoteFlashcardsPage> {
  bool get comparing => widget.note['style'] == 'Compare';

  Future<void> _study(Set<String> ids) async {
    if (!mounted) return;
    await context.open<void>(LearningPage(questionIds: ids));
  }

  @override
  Widget build(BuildContext context) {
    final book = context.read<Notebook>();
    final ids = book
        .noteQuestionIds(widget.note['id']?.toString() ?? '')
        .toSet();
    if (!comparing) {
      return LearningPage(questionIds: ids);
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
                onPressed: () => context.open<void>(
                  ComparisonLandscapePage(
                    question: {
                      'comparisonSides': sides.length >= 2
                          ? sides
                          : ['Idea', 'What the source says'],
                      'comparisonRows': sides.length >= 2
                          ? [
                              for (final entry in comparisons.entries)
                                {'feature': entry.key, 'values': entry.value},
                            ]
                          : [
                              for (final point in points)
                                {
                                  'feature': point.label,
                                  'values': {
                                    'Idea': point.group.isEmpty
                                        ? '—'
                                        : point.group,
                                    'What the source says': point.detail,
                                  },
                                },
                            ],
                    },
                  ),
                ),
                icon: const Icon(Icons.screen_rotation_outlined),
                label: const Text('View table in landscape'),
              ),
              Expanded(
                child: Card(
                  child: SingleChildScrollView(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        dataRowMinHeight: 56,
                        dataRowMaxHeight: 220,
                        columns: sides.length >= 2
                            ? [
                                const DataColumn(label: Text('Feature')),
                                for (final side in sides)
                                  DataColumn(label: Text(side)),
                              ]
                            : const [
                                DataColumn(label: Text('Feature')),
                                DataColumn(label: Text('Idea')),
                                DataColumn(label: Text('What the source says')),
                              ],
                        rows: sides.length >= 2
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
                                          child: Text(
                                            point.detail,
                                            softWrap: true,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _study(ids),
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
