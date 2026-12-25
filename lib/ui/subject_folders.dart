import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/subject_styles.dart';
import 'app_palette.dart';

/// Responsive grid of coloured subject folder cards showing each subject's
/// name and chapter count.
class SubjectFolders extends StatelessWidget {
  const SubjectFolders({
    super.key,
    required this.subjects,
    required this.onOpen,
  });

  final List<StudyRecord> subjects;
  final ValueChanged<StudyRecord> onOpen;

  // --- UI Builders ---

  Widget _buildFolderCard({
    required BuildContext context,
    required StudyRecord subject,
    required double width,
    required int chapterCount,
    required AppPalette palette,
  }) {
    final colour = subjectColour(subject);
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        color: palette.folder(colour),
        elevation: 1,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onOpen(subject),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 152),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.folder_rounded,
                    size: 36,
                    color: palette.folderAccent(colour),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    subject['name'],
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _chapterCountLabel(chapterCount),
                    style: TextStyle(color: palette.text),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final palette = AppPalette(
      Theme.of(context).brightness == Brightness.dark,
      colorFriendly: book.colorFriendlyPalette,
    );

    final chapterCounts = <String, int>{};
    for (final chapter in book.rows('chapter')) {
      final subjectId = chapter['subject'];
      if (subjectId is String) {
        chapterCounts[subjectId] = (chapterCounts[subjectId] ?? 0) + 1;
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // Preserve reading space when Android accessibility text is very large.
        final columns =
            constraints.maxWidth >= 280 &&
                MediaQuery.textScalerOf(context).scale(16) <= 28
            ? 2
            : 1;
        final cardWidth = (constraints.maxWidth - (columns - 1) * 12) / columns;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final subject in subjects)
              _buildFolderCard(
                context: context,
                subject: subject,
                width: cardWidth,
                chapterCount: chapterCounts[subject['id']] ?? 0,
                palette: palette,
              ),
          ],
        );
      },
    );
  }
}

String _chapterCountLabel(int count) =>
    '$count ${count == 1 ? 'chapter' : 'chapters'}';
