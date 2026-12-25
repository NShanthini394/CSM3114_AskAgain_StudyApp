import 'package:material_ui/material_ui.dart';

import '../data/study_languages.dart';
import '../services/source_notes.dart';
import '../services/visual_summary_generation.dart';
import 'common.dart';
import 'study_language_selector.dart';
import 'visual_notes_page.dart';

/// Input source modes supported when generating visual study notes.
enum NotesInput { pdf, text }

/// Lets learners pick a PDF or paste source notes, optionally filter pages
/// and language, and continue to the visual notes style screen.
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
  late final String _chapter = widget.chapter ?? '';
  final _scopeController = TextEditingController();

  Notes? _notes;
  String _scope = '';
  String _focus = '';
  String _title = '';
  String _text = '';
  String _language = studyLanguages.first;
  String _error = '';
  bool _opening = false;
  bool _picking = false;

  // --- Getters ---

  /// Parses the optional comma/dash page range (e.g. `2-6, 9`) against the
  /// loaded document and returns the matching pages, or an empty map if invalid.
  Map<int, String> get _selectedPages {
    final source = _notes;
    if (source == null) return {};
    if (_scope.trim().isEmpty) return source.pages;

    final pageNumbers = <int>{};
    for (final part in _scope.split(',')) {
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
      pageNumbers.addAll(
        source.pages.keys.where((page) => page >= first && page <= last),
      );
    }

    return Map.fromEntries(
      source.pages.entries.where((entry) => pageNumbers.contains(entry.key)),
    );
  }

  // --- Lifecycle ---

  @override
  void dispose() {
    _scopeController.dispose();
    super.dispose();
  }

  // --- Actions ---

  void _acceptNotes(Notes value) => setState(() {
    _notes = value;
    _scope = '';
    _scopeController.clear();
    _error = '';
  });

  Future<void> _choosePdf() async {
    if (_picking || _opening) return;
    setState(() {
      _picking = true;
      _error = '';
    });
    try {
      final value = await Notes.pdf();
      if (value != null && mounted) _acceptNotes(value);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _usePastedNotes() {
    try {
      final documentTitle = _title.trim().isEmpty
          ? 'Pasted notes'
          : _title.trim();
      _acceptNotes(Notes.text(documentTitle, _text));
    } catch (error) {
      setState(() => _error = error.toString());
    }
  }

  Future<void> _continueToStyle() async {
    if (_opening || _notes == null) return;
    final pages = _selectedPages;
    if (pages.isEmpty) {
      setState(() => _error = 'Choose a valid page range first.');
      return;
    }

    setState(() {
      _opening = true;
      _error = '';
    });
    await context.open<void>(
      VisualNotesCreatePage(
        subject: widget.subject,
        chapter: _chapter,
        notes: _notes!,
        pages: pages,
        focus: _focus,
        language: _language,
      ),
    );
    if (mounted) setState(() => _opening = false);
  }

  // --- UI Builders ---

  Widget _buildPasteNotesTile() => ExpansionTile(
    initiallyExpanded: widget.input == NotesInput.text,
    title: const Text('Paste notes'),
    childrenPadding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
    children: [
      TextField(
        decoration: const InputDecoration(labelText: 'Document title'),
        onChanged: (value) => _title = value,
      ),
      const SizedBox(height: 16),
      TextField(
        maxLines: 5,
        decoration: const InputDecoration(labelText: 'Notes'),
        onChanged: (value) => _text = value,
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: _opening ? null : _usePastedNotes,
        child: const Text('Use these notes'),
      ),
    ],
  );

  List<Widget> _buildSelectedNotesSection(Notes notes) {
    final pages = _selectedPages;
    return [
      Card(
        child: ListTile(
          leading: const Icon(Icons.description_outlined),
          title: Text(notes.name),
          subtitle: Text('${notes.pages.length} readable pages'),
        ),
      ),
      TextField(
        controller: _scopeController,
        decoration: InputDecoration(
          labelText: 'Pages (optional)',
          hintText: 'e.g. 2-6, 9',
          errorText: _scope.trim().isNotEmpty && pages.isEmpty
              ? 'Choose a valid page range within 1–${notes.pages.length}.'
              : null,
        ),
        onChanged: (value) => setState(() => _scope = value),
      ),
      TextField(
        decoration: const InputDecoration(
          labelText: 'Topic focus (optional)',
          hintText: 'Leave blank for a whole-document overview',
        ),
        onChanged: (value) => _focus = value,
      ),
      StudyLanguageSelector(
        value: _language,
        label: 'Notes language',
        onChanged: (value) => setState(() => _language = value),
      ),
      Text(
        '${pages.length} source pages selected • about ${visualSummaryRequestCount(pages)} AI requests',
      ),
      FilledButton.icon(
        onPressed: _opening || pages.isEmpty ? null : _continueToStyle,
        icon: const Icon(Icons.auto_awesome),
        label: Text(_opening ? 'Opening…' : 'Choose visual style'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create Notes with AI')),
    body: PageBody([
      const TitleLine('Generate study notes from your material'),
      const Text(
        'Choose a PDF or paste notes. AskAgain will turn the source into editable study points with page references and quotes you can check.',
      ),
      if (widget.input != NotesInput.text)
        OutlinedButton.icon(
          onPressed: _opening || _picking ? null : _choosePdf,
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: Text(_picking ? 'Reading PDF…' : 'Choose PDF'),
        ),
      if (widget.input != NotesInput.pdf) _buildPasteNotesTile(),
      if (_notes != null) ..._buildSelectedNotesSection(_notes!),
      if (_error.isNotEmpty)
        Text(
          _error,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ]),
  );
}
