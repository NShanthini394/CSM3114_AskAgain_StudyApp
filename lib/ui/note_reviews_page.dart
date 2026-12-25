import 'package:material_ui/material_ui.dart';

import 'visual_notes_page.dart';

/// Entry wrapper that opens the visual notes library scoped to [subject].
class NoteReviewsPage extends StatelessWidget {
  const NoteReviewsPage({super.key, required this.subject});

  final String subject;

  @override
  Widget build(BuildContext context) =>
      VisualNotesLibraryPage(subject: subject);
}
