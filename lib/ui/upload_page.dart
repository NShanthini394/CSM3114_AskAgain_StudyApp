import 'package:material_ui/material_ui.dart';

import '../data/study_languages.dart';
import '../services/source_notes.dart';
import '../services/visual_summary_generation.dart';
import 'common.dart';
import 'study_language_selector.dart';
import 'visual_notes_page.dart';

enum NotesInput { pdf, text }

class VisualNotesSourcePage extends StatefulWidget {
  const VisualNotesSourcePage({
    super.key,
    required this.subject,
    this.chapter,
    this.input,
  });

  final String subject;
  final String? chapter;
  final NotesInput? input;

  @override
  State<VisualNotesSourcePage> createState() => _VisualNotesSourcePageState();
}

class _VisualNotesSourcePageState extends State<VisualNotesSourcePage> {
  late String chapter = widget.chapter ?? '';
  Notes? notes;
  String scope = '';
  String focus = '';
  String title = '';
  String text = '';
  String language = studyLanguages.first;
  String error = '';
  bool opening = false;

  Map<int, String> get selected {
    final source = notes;
    if (source == null) return {};
    if (scope.trim().isEmpty) return source.pages;
    final numbers = <int>{};
    for (final part in scope.split(',')) {
      final range = part.trim().split('-');
      if (range.length > 2) return {};
      final first = int.tryParse(range.first.trim());
      final last = int.tryParse(range.last.trim());
      if (first == null ||
          last == null ||
          first < 1 ||
          last < first ||
          last > source.pages.keys.last) {
        return {};
      }
      numbers.addAll(
        source.pages.keys.where((page) => page >= first && page <= last),
      );
    }
    return Map.fromEntries(
      source.pages.entries.where((entry) => numbers.contains(entry.key)),
    );
  }

  void accept(Notes value) => setState(() {
    notes = value;
    scope = '';
    error = '';
  });

  Future<void> choosePdf() async {
    try {
      final value = await Notes.pdf();
      if (value != null && mounted) accept(value);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  void usePastedNotes() {
    try {
      accept(
        Notes.text(title.trim().isEmpty ? 'Pasted notes' : title.trim(), text),
      );
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  Future<void> create() async {
    if (opening || notes == null) return;
    if (selected.isEmpty) {
      setState(() => error = 'Choose a valid page range first.');
      return;
    }
    setState(() {
      opening = true;
      error = '';
    });
    await context.open<void>(
      VisualNotesCreatePage(
        subject: widget.subject,
        chapter: chapter,
        notes: notes!,
        pages: selected,
        focus: focus,
        language: language,
      ),
    );
    if (mounted) setState(() => opening = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Notes with AI')),
      body: PageBody([
        const TitleLine('Generate study notes from your material'),
        const Text(
          'Choose a PDF or paste notes. AskAgain will turn the source into editable study points with page references and quotes you can check.',
        ),
        if (widget.input != NotesInput.text)
          OutlinedButton.icon(
            onPressed: opening ? null : choosePdf,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Choose PDF'),
          ),
        if (widget.input != NotesInput.pdf)
          ExpansionTile(
            initiallyExpanded: widget.input == NotesInput.text,
            title: const Text('Paste notes'),
            children: [
              TextField(
                decoration: const InputDecoration(labelText: 'Document title'),
                onChanged: (value) => title = value,
              ),
              TextField(
                maxLines: 5,
                decoration: const InputDecoration(labelText: 'Notes'),
                onChanged: (value) => text = value,
              ),
              TextButton(
                onPressed: opening ? null : usePastedNotes,
                child: const Text('Use these notes'),
              ),
            ],
          ),
        if (notes != null) ...[
          Card(
            child: ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(notes!.name),
              subtitle: Text('${notes!.pages.length} readable pages'),
            ),
          ),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Pages (optional)',
              hintText: 'e.g. 2-6, 9',
            ),
            onChanged: (value) => setState(() => scope = value),
          ),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Topic focus (optional)',
              hintText: 'Leave blank for a whole-document overview',
            ),
            onChanged: (value) => focus = value,
          ),
          StudyLanguageSelector(
            value: language,
            label: 'Notes language',
            onChanged: (value) => setState(() => language = value),
          ),
          Text(
            '${selected.length} source pages selected • about ${visualSummaryRequestCount(selected)} AI requests',
          ),
          FilledButton.icon(
            onPressed: opening || selected.isEmpty ? null : create,
            icon: const Icon(Icons.auto_awesome),
            label: Text(opening ? 'Opening…' : 'Choose visual style'),
          ),
        ],
        if (error.isNotEmpty)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ]),
    );
  }
}
