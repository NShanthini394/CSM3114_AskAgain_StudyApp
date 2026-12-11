import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/subject_styles.dart';
import 'app_palette.dart';

class ComparisonLandscapePage extends StatefulWidget {
  const ComparisonLandscapePage({super.key, required this.question});
  final Map<String, dynamic> question;

  @override
  State<ComparisonLandscapePage> createState() => _ComparisonLandscapeState();
}

class _ComparisonLandscapeState extends State<ComparisonLandscapePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    });
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(const []);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.question['comparisonRows'] as List? ?? const [];
    final sides = (widget.question['comparisonSides'] as List? ?? const [])
        .cast<String>();
    final book = context.watch<Notebook>();
    final palette = AppPalette(
      Theme.of(context).brightness == Brightness.dark,
      colorFriendly: book.colorFriendlyPalette,
    );
    final subjectId = widget.question['subject'] as String?;
    final accent = subjectId == null
        ? Theme.of(context).colorScheme.primary
        : palette.folderAccent(subjectColour(book.records[subjectId]));
    return Scaffold(
      appBar: AppBar(title: const Text('Comparison table')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Card(
            color: palette.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: accent.withValues(alpha: .45), width: 1.5),
            ),
            child: SingleChildScrollView(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  dataRowMinHeight: 56,
                  dataRowMaxHeight: 240,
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
                                width: 250,
                                child: Text(
                                  (row['values'] as Map?)?[side]?.toString() ??
                                      '—',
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
      ),
    );
  }
}
