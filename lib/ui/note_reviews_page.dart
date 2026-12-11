import 'package:material_ui/material_ui.dart';

import 'visual_notes_page.dart';

class NoteReviewsPage extends StatelessWidget {
  const NoteReviewsPage({super.key, required this.subject});
  final String subject;

  @override
  Widget build(BuildContext context) =>
      VisualNotesLibraryPage(subject: subject);
}
