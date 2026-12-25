import 'package:material_ui/material_ui.dart';

import '../data/notebook.dart';
import '../data/visual_summary.dart';
import 'chapter_selector.dart';
import 'common.dart';
import 'note_flashcards_page.dart';
import 'upload_page.dart';
import 'visual_notes_page.dart';

/// Entry screen allowing the learner to create study notes manually or with AI.
class CreateNotesPage extends StatefulWidget {
  const CreateNotesPage({super.key, required this.subject, this.chapter = ''});

  final String subject;
  final String chapter;

  @override
  State<CreateNotesPage> createState() => _CreateNotesPageState();
}

class _CreateNotesPageState extends State<CreateNotesPage> {
  // --- Fields ---

  late String _selectedChapter = widget.chapter;

  // --- Actions ---

  Future<void> _openManualEditor() async {
    final saved = await context.open<StudyRecord>(
      VisualNotesEditorPage(
        summary: const VisualSummary(
          title: '',
          takeaway: '',
          style: 'Concept map',
          nodes: [],
        ),
        subject: widget.subject,
        chapter: _selectedChapter,
        sourceName: '',
        sourceFingerprint: '',
        focus: '',
        sourcePages: const [],
        manual: true,
      ),
    );
    if (saved != null && mounted) {
      context.open<void>(NoteFlashcardsPage(note: saved));
    }
  }

  void _openAiSourcePage() {
    context.open(
      VisualNotesSourcePage(subject: widget.subject, chapter: _selectedChapter),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Notes')),
      body: PageBody([
        const TitleLine('How would you like to create notes?'),
        ChapterSelector(
          subject: widget.subject,
          value: _selectedChapter,
          onChanged: (value) => setState(() => _selectedChapter = value),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.edit_note_outlined),
            title: const Text('Create Notes Manually'),
            subtitle: const Text(
              'Write note points and add an optional photo.',
            ),
            onTap: _openManualEditor,
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.auto_awesome),
            title: const Text('Create Notes with AI'),
            subtitle: const Text(
              'Generate source-linked study points from a PDF or pasted notes.',
            ),
            onTap: _openAiSourcePage,
          ),
        ),
      ]),
    );
  }
}
