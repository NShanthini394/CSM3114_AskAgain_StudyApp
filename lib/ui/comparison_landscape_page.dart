import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/subject_styles.dart';
import 'app_palette.dart';

/// Full-screen landscape view of a question's feature-by-feature comparison table.
class ComparisonLandscapePage extends StatefulWidget {
  const ComparisonLandscapePage({super.key, required this.question});

  final Map<String, dynamic> question;

  @override
  State<ComparisonLandscapePage> createState() =>
      _ComparisonLandscapePageState();
}

class _ComparisonLandscapePageState extends State<ComparisonLandscapePage> {
  // --- Lifecycle ---

  @override
  void initState() {
    super.initState();
    // Lock orientation to landscape after the first frame so route transition stays smooth.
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
    // Restore default device orientation preferences when leaving the page.
    SystemChrome.setPreferredOrientations(const []);
    super.dispose();
  }

  // --- UI Builders ---

  Widget _buildComparisonTable(List<dynamic> rows, List<String> sides) {
    return SingleChildScrollView(
      child: SingleChildScrollView(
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
                        width: 250,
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.question['comparisonRows'] as List? ?? const [];
    final sides = (widget.question['comparisonSides'] as List? ?? const [])
        .cast<String>();
    final book = context.watch<Notebook>();
    final theme = Theme.of(context);
    final palette = AppPalette(
      theme.brightness == Brightness.dark,
      colorFriendly: book.colorFriendlyPalette,
    );
    final subjectId = widget.question['subject'] as String?;
    final accent = subjectId == null
        ? theme.colorScheme.primary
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
              side: BorderSide(
                color: accent.withValues(alpha: .45),
                width: 1.5,
              ),
            ),
            child: _buildComparisonTable(rows, sides),
          ),
        ),
      ),
    );
  }
}
