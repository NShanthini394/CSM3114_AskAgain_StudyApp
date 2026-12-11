import 'package:material_ui/material_ui.dart';

import '../data/notebook.dart';
import '../data/visual_summary.dart';
import 'chapter_selector.dart';
import 'common.dart';
import 'note_flashcards_page.dart';
import 'upload_page.dart';
import 'visual_notes_page.dart';

class CreateNotesPage extends StatefulWidget {
  const CreateNotesPage({super.key, required this.subject, this.chapter = ''});

  final String subject;
  final String chapter;

  @override
  State<CreateNotesPage> createState() => _CreateNotesPageState();
}

class _CreateNotesPageState extends State<CreateNotesPage> {
  late String chapter = widget.chapter;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create Notes')),
    body: PageBody([
      const TitleLine('How would you like to create notes?'),
      ChapterSelector(
        subject: widget.subject,
        value: chapter,
        onChanged: (value) => setState(() => chapter = value),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.edit_note_outlined),
          title: const Text('Create Notes Manually'),
          subtitle: const Text('Write note points and add an optional photo.'),
          onTap: () => context
              .open<StudyRecord>(
                VisualNotesEditorPage(
                  summary: const VisualSummary(
                    title: '',
                    takeaway: '',
                    style: 'Concept map',
                    nodes: [],
                  ),
                  subject: widget.subject,
                  chapter: chapter,
                  sourceName: '',
                  sourceFingerprint: '',
                  focus: '',
                  sourcePages: const [],
                  manual: true,
                ),
              )
              .then((saved) {
                if (saved != null && context.mounted) {
                  context.open<void>(NoteFlashcardsPage(note: saved));
                }
              }),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.auto_awesome),
          title: const Text('Create Notes with AI'),
          subtitle: const Text(
            'Generate source-linked study points from a PDF or pasted notes.',
          ),
          onTap: () => context.open(
            VisualNotesSourcePage(subject: widget.subject, chapter: chapter),
          ),
        ),
      ),
    ]),
  );
}
