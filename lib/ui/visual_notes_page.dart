import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/study_rules.dart';
import '../data/visual_summary.dart';
import '../services/generation_input.dart';
import '../services/note_image_store.dart';
import '../services/source_notes.dart';
import '../services/visual_notes_job.dart';
import '../services/visual_summary_generation.dart';
import 'chapter_selector.dart';
import 'common.dart';
import 'note_attached_image.dart';
import 'note_flashcards_page.dart';
import 'study_language_selector.dart';

/// Configures layout style, point count, focus, and language before starting
/// a background AI visual-notes generation job.
class VisualNotesCreatePage extends StatefulWidget {
  const VisualNotesCreatePage({
    super.key,
    required this.subject,
    required this.chapter,
    required this.notes,
    required this.pages,
    required this.focus,
    required this.language,
  });

  final String subject;
  final String chapter;
  final Notes notes;
  final Map<int, String> pages;
  final String focus;
  final String language;

  @override
  State<VisualNotesCreatePage> createState() => _VisualNotesCreatePageState();
}

class _VisualNotesCreatePageState extends State<VisualNotesCreatePage> {
  String _style = 'Concept map';
  String _nodeCount = 'Auto';
  late String _focus = widget.focus;
  late String _language = widget.language;
  String _error = '';
  bool _starting = false;
  late final _focusController = TextEditingController(text: _focus);

  // --- Getters ---

  int get _estimatedRequests => visualSummaryRequestCount(widget.pages);

  int? get _selectedNodeLimit =>
      _nodeCount == 'Auto' ? null : int.parse(_nodeCount);

  int _estimatedNodesFor(String depth) =>
      _selectedNodeLimit ??
      visualSummaryAutoNodeLimit(widget.pages, explanationDepth: depth);

  // --- Lifecycle ---

  @override
  void dispose() {
    _focusController.dispose();
    super.dispose();
  }

  // --- Actions ---

  Future<bool> _checkDailyAllowance(Notebook book) async {
    try {
      final usageDoc = book.collection.doc(
        'usage-${today(DateTime.now().toUtc()).replaceAll('-', '')}',
      );
      final used = (await usageDoc.get()).data()?['requests'] as int? ?? 0;
      if (!mounted) return false;

      if (!withinDailyGenerationAllowance(
        usedRequests: used,
        requestedRequests: _estimatedRequests,
        requestedPages: widget.pages.length,
        requestedQuestions: 1,
      )) {
        setState(() {
          _starting = false;
          _error =
              'These notes need $_estimatedRequests AI requests; your '
              'account has ${math.max(0, dailyGenerationRequestAllowance - used)} '
              'left today. Choose fewer pages or try tomorrow. Google’s shared '
              'free quota may be lower.';
        });
        return false;
      }
      return true;
    } catch (error) {
      if (mounted) {
        setState(() {
          _starting = false;
          _error = generationFailureMessage(error);
        });
      }
      return false;
    }
  }

  Future<void> _create() async {
    if (_starting) return;
    final book = context.book;

    if (!book.cloud) {
      setState(() {
        _error =
            'Creating notes with AI requires the Firebase-connected build.';
      });
      return;
    }
    if (VisualNotesJob.instance.visible) {
      setState(() {
        _error = VisualNotesJob.instance.running
            ? 'Notes are already being created. Check progress on Home.'
            : 'Review or dismiss the current notes result from Home first.';
      });
      return;
    }
    if (widget.pages.isEmpty) {
      setState(() => _error = 'Choose a valid page range first.');
      return;
    }
    if (_estimatedRequests > dailyGenerationRequestAllowance) {
      setState(() {
        _error =
            'This selection needs about $_estimatedRequests AI requests. '
            'AskAgain allows $dailyGenerationRequestAllowance per day for '
            'this account. Choose fewer pages.';
      });
      return;
    }

    setState(() {
      _starting = true;
      _error = '';
    });

    if (!await _checkDailyAllowance(book)) return;
    if (!mounted) return;

    final depth = profileExplanationDepth(book.profile);
    final estimatedNodes = _estimatedNodesFor(depth);
    final chunkCount = visualSummaryChunks(widget.pages).length;
    final accepted = await confirm(
      context,
      'Create notes with AI?',
      'Send text from ${widget.pages.length} selected pages of “${widget.notes.name}” to Gemini? AskAgain will create about $estimatedNodes study points ($depth) using about $_estimatedRequests AI request${_estimatedRequests == 1 ? '' : 's'} and a ${_style.toLowerCase()} layout. Long notes are split into $chunkCount sections and combined. Each point includes a source quote and page reference.',
    );
    if (!mounted) return;
    if (!accepted) {
      setState(() => _starting = false);
      return;
    }

    final subject = book.records[widget.subject];
    final jobStarted = VisualNotesJob.instance.start(
      book: book,
      notes: widget.notes,
      pages: widget.pages,
      subject: widget.subject,
      chapter: widget.chapter,
      style: _style,
      focus: _focus.trim(),
      language: _language,
      subjectName: subject?['name']?.toString() ?? 'Study notes',
      chapterName: book.records[widget.chapter]?['name']?.toString() ?? '',
      nodeLimit: _selectedNodeLimit,
    );

    if (jobStarted && mounted) {
      Navigator.popUntil(context, (route) => route.isFirst);
    } else if (mounted) {
      setState(() {
        _starting = false;
        _error = 'Another notes task is already running.';
      });
    }
  }

  // --- UI Builders ---

  Widget _buildSummaryCard(
    BuildContext context,
    String depth,
    int estimatedNodes,
    int chunkCount,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.notes.name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            '${widget.pages.length} selected pages • about $estimatedNodes notes ($depth) • $_estimatedRequests AI request${_estimatedRequests == 1 ? '' : 's'}',
          ),
          if (chunkCount > 1)
            Text(
              'Long note plan: $chunkCount sections, then one combined set of notes.',
            ),
          if (_estimatedRequests > dailyGenerationRequestAllowance)
            Text(
              'This selection needs about $_estimatedRequests requests, above the $dailyGenerationRequestAllowance-request daily limit. Select fewer pages to continue.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
  );

  Widget _buildLayoutDropdown() => DropdownButtonFormField<String>(
    isExpanded: true,
    initialValue: _style,
    decoration: InputDecoration(
      labelText: 'Notes layout',
      helperText: switch (_style) {
        'Process' => 'Put actions or events in the order they happen.',
        'Compare' => 'Show shared features side by side in a table.',
        _ => 'Show key ideas and how they connect.',
      },
    ),
    items: const [
      DropdownMenuItem(value: 'Process', child: Text('Process steps')),
      DropdownMenuItem(value: 'Compare', child: Text('Compare ideas')),
      DropdownMenuItem(value: 'Concept map', child: Text('Concept map')),
    ],
    onChanged: _starting ? null : (value) => setState(() => _style = value!),
  );

  Widget _buildNodeCountDropdown(
    String depth,
  ) => DropdownButtonFormField<String>(
    isExpanded: true,
    initialValue: _nodeCount,
    decoration: InputDecoration(
      labelText: 'Number of notes',
      helperText:
          'Auto adjusts the count to your material and Explanation Depth ($depth).',
    ),
    items: const [
      DropdownMenuItem(value: 'Auto', child: Text('Auto based on content')),
      DropdownMenuItem(value: '8', child: Text('Up to 8')),
      DropdownMenuItem(value: '15', child: Text('Up to 15')),
      DropdownMenuItem(value: '30', child: Text('Up to 30')),
      DropdownMenuItem(value: '50', child: Text('Up to 50')),
    ],
    onChanged: _starting
        ? null
        : (value) => setState(() => _nodeCount = value!),
  );

  @override
  Widget build(BuildContext context) {
    final depth = profileExplanationDepth(context.watch<Notebook>().profile);
    final estimatedNodes = _estimatedNodesFor(depth);
    final chunkCount = visualSummaryChunks(widget.pages).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Create Notes with AI')),
      body: PageBody([
        const TitleLine('Turn your source into study notes'),
        const Text(
          'AskAgain extracts key ideas as note points. Each point includes a source page and a quote you can check.',
        ),
        _buildSummaryCard(context, depth, estimatedNodes, chunkCount),
        _buildLayoutDropdown(),
        _buildNodeCountDropdown(depth),
        TextField(
          enabled: !_starting,
          controller: _focusController,
          decoration: const InputDecoration(
            labelText: 'Topic focus (optional)',
            hintText: 'e.g. how a random forest makes a prediction',
          ),
          onChanged: (value) => _focus = value,
        ),
        StudyLanguageSelector(
          value: _language,
          label: 'Notes language',
          enabled: !_starting,
          onChanged: (value) => setState(() => _language = value),
        ),
        if (_starting)
          const LinearProgressIndicator()
        else
          FilledButton.icon(
            onPressed: _estimatedRequests > dailyGenerationRequestAllowance
                ? null
                : _create,
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Generate Notes'),
          ),
        const Text(
          'The daily AI request allowance applies. Requests already sent may still count if processing is interrupted.',
        ),
        if (_error.isNotEmpty)
          Text(
            _error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ]),
    );
  }
}

/// Editor for reviewing AI-generated notes or creating/updating manual notes,
/// including note points, flashcard prompts, source quotes, and attached photos.
class VisualNotesEditorPage extends StatefulWidget {
  const VisualNotesEditorPage({
    super.key,
    required this.summary,
    required this.subject,
    required this.chapter,
    required this.sourceName,
    required this.sourceFingerprint,
    required this.focus,
    required this.sourcePages,
    this.manual = false,
    this.existingRecord,
  });

  final VisualSummary summary;
  final String subject;
  final String chapter;
  final String sourceName;
  final String sourceFingerprint;
  final String focus;
  final List<int> sourcePages;
  final bool manual;
  final StudyRecord? existingRecord;

  @override
  State<VisualNotesEditorPage> createState() => _VisualNotesEditorPageState();
}

class _VisualNotesEditorPageState extends State<VisualNotesEditorPage> {
  late final _titleController = TextEditingController(
    text: widget.summary.title,
  );
  late final _takeawayController = TextEditingController(
    text: widget.summary.takeaway,
  );
  late final _points = [
    for (final node in widget.summary.nodes) _NotePointDraft.fromNode(node),
  ];
  final _picker = ImagePicker();

  late String _chapter = widget.chapter;
  bool _pickingImage = false;
  bool _saving = false;
  bool _dirty = false;
  bool _discardDialogOpen = false;
  String _error = '';

  // --- Lifecycle ---

  @override
  void dispose() {
    _titleController.dispose();
    _takeawayController.dispose();
    for (final point in _points) {
      point.dispose();
    }
    super.dispose();
  }

  // --- Actions ---

  void _addPoint() => setState(() {
    _dirty = true;
    _points.add(_NotePointDraft.empty());
  });

  void _removePoint(int index) {
    late final _NotePointDraft removed;
    setState(() {
      _dirty = true;
      removed = _points.removeAt(index);
    });
    // Dispose controllers after the frame finishes removing the card widgets.
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Future<void> _addImage(String pointId, ImageSource source) async {
    if (_pickingImage || _saving) return;
    _pickingImage = true;
    try {
      final image = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 75,
      );
      if (image == null || !mounted) return;

      final bytes = await image.readAsBytes();
      if (!mounted) return;

      final index = _points.indexWhere((point) => point.id == pointId);
      if (index < 0) return;

      setState(() {
        _dirty = true;
        _points[index]
          ..pendingBytes = bytes
          ..contentType = image.mimeType ?? 'image/jpeg';
        _error = '';
      });
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not add that image: $error');
    } finally {
      _pickingImage = false;
    }
  }

  List<(_NotePointDraft, String, String)>? _validatePoints() {
    final validPoints = <(_NotePointDraft, String, String)>[];
    for (final point in _points) {
      final label = point.label.text.trim();
      final detail = point.detail.text.trim();
      if (label.isEmpty && detail.isEmpty) continue;
      if (label.isEmpty || detail.isEmpty) {
        setState(() {
          _error = 'Fill in both the point title and explanation, or remove the point.';
        });
        return null;
      }
      validPoints.add((point, label, detail));
    }
    if (validPoints.isEmpty) {
      setState(() => _error = 'Add at least one note point before saving.');
      return null;
    }
    return validPoints;
  }

  Future<void> _cleanupRemovedImages(
    StudyRecord? previousRecord,
    List<VisualSummaryNode> savedNodes,
  ) async {
    final keptPaths = savedNodes
        .map((node) => node.imagePath)
        .whereType<String>()
        .toSet();
    final oldNodes = (previousRecord?['nodes'] as List? ?? const [])
        .whereType<Map>()
        .map(VisualSummaryNode.fromMap);
    for (final oldPath
        in oldNodes.map((node) => node.imagePath).whereType<String>()) {
      if (!keptPaths.contains(oldPath)) {
        try {
          await NoteImageStore.delete(oldPath);
        } catch (_) {}
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Add a title before saving.');
      return;
    }
    final validPoints = _validatePoints();
    if (validPoints == null) return;

    setState(() {
      _saving = true;
      _error = '';
    });

    final previousRecord = widget.existingRecord;
    final noteId = previousRecord?['id']?.toString() ?? newId();
    final book = context.book;
    final nodes = <VisualSummaryNode>[];
    final uploadedPaths = <String>[];
    final navigator = Navigator.of(context);

    try {
      for (final (point, label, detail) in validPoints) {
        String? imagePath = point.imagePath;
        String? imageData = point.imageData;
        if (point.pendingBytes != null) {
          final storedImage = await NoteImageStore.save(
            book: book,
            noteId: noteId,
            pointId: '${point.id}-${DateTime.now().microsecondsSinceEpoch}',
            bytes: point.pendingBytes!,
            contentType: point.contentType,
          );
          imagePath = storedImage.path;
          imageData = storedImage.data;
          if (imagePath != null) uploadedPaths.add(imagePath);
        }
        nodes.add(
          VisualSummaryNode(
            id: point.id,
            label: label,
            frontQuestion: point.frontQuestion.text.trim(),
            detail: detail,
            sourcePage: point.sourcePage,
            evidence: point.evidence,
            group: point.group,
            imagePath: imagePath,
            imageData: imageData,
          ),
        );
      }

      final nodeLabels = nodes.map((node) => node.label).toSet();
      final links = widget.summary.links
          .where(
            (link) =>
                nodeLabels.contains(link.from) && nodeLabels.contains(link.to),
          )
          .toList();

      final row = <String, dynamic>{
        ...?previousRecord,
        'id': noteId,
        'kind': 'studyNote',
        'sourceType': widget.manual ? 'manual' : 'ai',
        'subject': widget.subject,
        'chapter': _chapter,
        'document': widget.manual ? title : widget.sourceName,
        'sourceFingerprint': widget.sourceFingerprint,
        'focus': widget.focus,
        'sourcePages': widget.sourcePages,
        'style': widget.manual ? 'Manual' : widget.summary.style,
        'title': title,
        'takeaway': _takeawayController.text.trim(),
        'nodes': [for (final node in nodes) node.toMap()],
        'links': [for (final link in links) link.toMap()],
        'createdAt':
            previousRecord?['createdAt'] ??
            DateTime.now().toUtc().toIso8601String(),
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      };

      await book.save(row);
      await _cleanupRemovedImages(previousRecord, nodes);
      if (mounted) navigator.pop(row);
    } catch (error) {
      // Roll back any newly uploaded images if saving the note record failed.
      for (final path in uploadedPaths) {
        try {
          await NoteImageStore.delete(path);
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.toString();
        });
      }
    }
  }

  Future<void> _discardDraft() async {
    if (_discardDialogOpen) return;
    _discardDialogOpen = true;
    final confirmed = await confirm(
      context,
      widget.existingRecord != null
          ? 'Discard changes?'
          : widget.manual
          ? 'Discard notes?'
          : 'Discard generated notes?',
      'This will remove the notes draft and your unsaved changes. Your source file will not be deleted.',
    );
    _discardDialogOpen = false;
    if (!confirmed || !mounted) return;

    if (!widget.manual && widget.existingRecord == null) {
      VisualNotesJob.instance.dismiss();
    }
    Navigator.pop(context);
  }

  // --- UI Builders ---

  List<Widget> _buildPointImageSection(_NotePointDraft point, bool hasImage) =>
      [
        if (hasImage) ...[
          const SizedBox(height: 8),
          NoteAttachedImage(
            path: point.imagePath,
            data: point.imageData,
            previewBytes: point.pendingBytes,
          ),
          TextButton.icon(
            onPressed: _saving
                ? null
                : () => setState(() {
                    _dirty = true;
                    point.pendingBytes = null;
                    point.imagePath = null;
                    point.imageData = null;
                  }),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Remove image'),
          ),
        ],
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _saving
                  ? null
                  : () => _addImage(point.id, ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(hasImage ? 'Replace photo' : 'Add photo'),
            ),
            OutlinedButton.icon(
              onPressed: _saving
                  ? null
                  : () => _addImage(point.id, ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Take photo'),
            ),
          ],
        ),
      ];

  Widget _buildNotePointCard(int index) {
    final point = _points[index];
    final hasImage =
        point.pendingBytes != null ||
        point.imagePath != null ||
        point.imageData != null;

    return Card(
      key: ValueKey(point.id),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Point ${index + 1}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Remove point',
                  onPressed: _saving ? null : () => _removePoint(index),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            TextField(
              controller: point.label,
              enabled: !_saving,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Point title'),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            TextField(
              controller: point.frontQuestion,
              enabled: !_saving,
              maxLength: 180,
              decoration: const InputDecoration(
                labelText: 'Flashcard question (front)',
                hintText: 'Ask a clear question about this point',
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            TextField(
              controller: point.detail,
              enabled: !_saving,
              maxLines: 4,
              maxLength: 1500,
              decoration: const InputDecoration(labelText: 'Explanation'),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            if (point.sourcePage != null) ...[
              Chip(
                avatar: const Icon(Icons.menu_book_outlined, size: 18),
                label: Text('Source page ${point.sourcePage}'),
              ),
              if (point.evidence.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Check source quote'),
                  children: [Text('“${point.evidence}”')],
                ),
            ],
            ..._buildPointImageSection(point, hasImage),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existingRecord != null;
    final needsConfirmation = _dirty || (!widget.manual && !editing);
    final screenTitle = widget.manual
        ? (editing ? 'Edit Notes' : 'Create Notes Manually')
        : (editing ? 'Edit Notes' : 'Review AI Notes');

    return PopScope(
      canPop: !_saving && !needsConfirmation,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _saving) return;
        if (needsConfirmation) {
          _discardDraft();
        } else {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(screenTitle)),
        body: PageBody([
          TextField(
            controller: _titleController,
            enabled: !_saving,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Notes title'),
            onChanged: (_) => setState(() => _dirty = true),
          ),
          ChapterSelector(
            subject: widget.subject,
            value: _chapter,
            onChanged: (value) => setState(() {
              _chapter = value;
              _dirty = true;
            }),
          ),
          if (!widget.manual)
            TextField(
              controller: _takeawayController,
              enabled: !_saving,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Main takeaway (optional)',
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
          const TitleLine('Note points'),
          for (var index = 0; index < _points.length; index++)
            _buildNotePointCard(index),
          OutlinedButton.icon(
            onPressed: _saving || _points.length >= 80 ? null : _addPoint,
            icon: const Icon(Icons.add),
            label: const Text('Add note point'),
          ),
          OutlinedButton.icon(
            onPressed: _saving
                ? null
                : (editing && !_dirty
                      ? () => Navigator.pop(context)
                      : _discardDraft),
            icon: Icon(editing ? Icons.arrow_back : Icons.delete_outline),
            label: Text(
              editing
                  ? 'Cancel'
                  : widget.manual
                  ? 'Discard notes'
                  : 'Discard generated notes',
            ),
          ),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.bookmark_add_outlined),
            label: Text(_saving ? 'Saving…' : 'Save and Read as Flashcards'),
          ),
          if (_error.isNotEmpty)
            Text(
              _error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ]),
      ),
    );
  }
}

class _NotePointDraft {
  _NotePointDraft({
    required this.id,
    required String label,
    String frontQuestion = '',
    required String detail,
    this.sourcePage,
    this.evidence = '',
    this.group = '',
    this.imagePath,
    this.imageData,
  }) : label = TextEditingController(text: label),
       frontQuestion = TextEditingController(text: frontQuestion),
       detail = TextEditingController(text: detail);

  factory _NotePointDraft.empty() =>
      _NotePointDraft(id: newId(), label: '', detail: '');

  factory _NotePointDraft.fromNode(VisualSummaryNode node) => _NotePointDraft(
    id: node.id.isEmpty ? newId() : node.id,
    label: node.label,
    frontQuestion: node.frontQuestion,
    detail: node.detail,
    sourcePage: node.sourcePage,
    evidence: node.evidence,
    group: node.group,
    imagePath: node.imagePath,
    imageData: node.imageData,
  );

  final String id;
  final TextEditingController label;
  final TextEditingController frontQuestion;
  final TextEditingController detail;
  final int? sourcePage;
  final String evidence;
  final String group;
  String? imagePath;
  String? imageData;
  Uint8List? pendingBytes;
  String contentType = 'image/jpeg';

  void dispose() {
    label.dispose();
    frontQuestion.dispose();
    detail.dispose();
  }
}

/// Lists saved AI and manual study notes for a subject or chapter with actions
/// to read as flashcards, edit, or delete.
class VisualNotesLibraryPage extends StatelessWidget {
  const VisualNotesLibraryPage({
    super.key,
    required this.subject,
    this.chapter,
  });

  final String subject;
  final String? chapter;

  // --- Actions ---

  Future<void> _edit(
    BuildContext context,
    StudyRecord row,
    String subject,
  ) async {
    final saved = await context.open<StudyRecord>(
      VisualNotesEditorPage(
        summary: VisualSummary.fromMap(row),
        subject: subject,
        chapter: row['chapter']?.toString() ?? '',
        sourceName: row['document']?.toString() ?? '',
        sourceFingerprint: row['sourceFingerprint']?.toString() ?? '',
        focus: row['focus']?.toString() ?? '',
        sourcePages: (row['sourcePages'] as List? ?? const [])
            .whereType<num>()
            .map((number) => number.toInt())
            .toList(),
        manual: row['sourceType'] == 'manual',
        existingRecord: row,
      ),
    );
    if (saved != null && context.mounted) {
      await context.open<void>(NoteFlashcardsPage(note: saved));
    }
  }

  Future<void> _delete(BuildContext context, StudyRecord row) async {
    final confirmed = await confirm(
      context,
      'Delete saved notes?',
      '“${row['title'] ?? 'Study notes'}” and its note points will be removed.',
    );
    if (!confirmed || !context.mounted) return;

    try {
      final book = context.book;
      await book.change([], [row['id'] as String]);
      for (final node in (row['nodes'] as List? ?? const []).whereType<Map>()) {
        final path = VisualSummaryNode.fromMap(node).imagePath;
        if (path != null) {
          try {
            await NoteImageStore.delete(path);
          } catch (_) {}
        }
      }
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  // --- UI Builders ---

  Widget _buildNoteCard(BuildContext context, Notebook book, StudyRecord row) {
    final chapterName =
        book.records[row['chapter']]?['name'] ?? 'Unassigned chapter';
    final isManual = row['sourceType'] == 'manual';

    return Card(
      child: ListTile(
        leading: Icon(isManual ? Icons.edit_note_outlined : Icons.auto_awesome),
        title: Text(row['title']?.toString() ?? 'Study notes'),
        subtitle: Text(
          isManual
              ? 'Manual notes • $chapterName'
              : 'From ${row['document'] ?? 'notes'} • $chapterName',
        ),
        trailing: PopupMenuButton<String>(
          tooltip: 'Note options',
          onSelected: (action) {
            if (action == 'read') {
              context.open(NoteFlashcardsPage(note: row));
            } else if (action == 'edit') {
              _edit(context, row, subject);
            } else if (action == 'delete') {
              _delete(context, row);
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'read', child: Text('Read notes')),
            PopupMenuItem(value: 'edit', child: Text('Edit notes')),
            PopupMenuItem(value: 'delete', child: Text('Delete notes')),
          ],
        ),
        onTap: () => context.open(NoteFlashcardsPage(note: row)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final rows =
        [...book.rows('studyNote'), ...book.rows('visualSummary')].where((row) {
          if (row['subject'] != subject) return false;
          if (chapter != null && row['chapter'] != chapter) return false;
          return true;
        }).toList()..sort(
          (first, second) => (second['updatedAt'] ?? second['createdAt'] ?? '')
              .toString()
              .compareTo(
                (first['updatedAt'] ?? first['createdAt'] ?? '').toString(),
              ),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(chapter == null ? 'Saved Notes' : 'Chapter Notes'),
      ),
      body: rows.isEmpty
          ? const PageBody([
              Text(
                'No saved notes here yet. Create notes manually or with AI.',
              ),
            ])
          : PageBody([
              for (final row in rows) _buildNoteCard(context, book, row),
            ]),
    );
  }
}
