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
import 'common.dart';
import 'note_attached_image.dart';
import 'note_flashcards_page.dart';
import 'chapter_selector.dart';
import 'study_language_selector.dart';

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
  String style = 'Concept map';
  String nodeCount = 'Auto';
  late String focus = widget.focus;
  late String language = widget.language;
  String error = '';
  bool starting = false;
  late final focusController = TextEditingController(text: focus);

  @override
  void dispose() {
    focusController.dispose();
    super.dispose();
  }

  int get estimatedRequests => visualSummaryRequestCount(widget.pages);
  int? get selectedNodeLimit => nodeCount == 'Auto' ? null : int.parse(nodeCount);
  int get estimatedNodes => selectedNodeLimit ?? visualSummaryAutoNodeLimit(widget.pages);

  Future<void> create() async {
    if (starting) return;
    final book = context.book;
    if (!book.cloud) {
      setState(() {
        error = 'Creating notes with AI requires the Firebase-connected build.';
      });
      return;
    }
    if (VisualNotesJob.instance.visible) {
      setState(() {
        error = VisualNotesJob.instance.running
            ? 'Notes are already being created. Check progress on Home.'
            : 'Review or dismiss the current notes result from Home first.';
      });
      return;
    }
    if (widget.pages.isEmpty) {
      setState(() => error = 'Choose a valid page range first.');
      return;
    }
    if (estimatedRequests > dailyGenerationRequestAllowance) {
      setState(() {
        error =
            'This selection needs about $estimatedRequests AI requests. '
            'AskAgain allows $dailyGenerationRequestAllowance per day for '
            'this account. Choose fewer pages.';
      });
      return;
    }

    setState(() {
      starting = true;
      error = '';
    });
    try {
      final usage = book.collection.doc(
        'usage-${today(DateTime.now().toUtc()).replaceAll('-', '')}',
      );
      final used = (await usage.get()).data()?['requests'] as int? ?? 0;
      if (!mounted) return;
      if (!withinDailyGenerationAllowance(
        usedRequests: used,
        requestedRequests: estimatedRequests,
        requestedPages: widget.pages.length,
        requestedQuestions: 1,
      )) {
        setState(() {
          starting = false;
          error =
              'These notes need $estimatedRequests AI requests; your '
              'account has ${math.max(0, dailyGenerationRequestAllowance - used)} '
              'left today. Choose fewer pages or try tomorrow. Google’s shared '
              'free quota may be lower.';
        });
        return;
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          starting = false;
          error = generationFailureMessage(e);
        });
      }
      return;
    }

    final chunkCount = visualSummaryChunks(widget.pages).length;
    final accepted = await confirm(
      context,
      'Create notes with AI?',
      'Send text from ${widget.pages.length} selected pages of “${widget.notes.name}” to Gemini? AskAgain will create up to about $estimatedNodes content-based notes using about $estimatedRequests AI request${estimatedRequests == 1 ? '' : 's'} and a ${style.toLowerCase()} layout. Long notes are split into $chunkCount sections and combined. Each point includes a source quote and page reference.',
    );
    if (!mounted) return;
    if (!accepted) {
      setState(() => starting = false);
      return;
    }

    final subject = book.records[widget.subject];
    final acceptedJob = VisualNotesJob.instance.start(
      book: book,
      notes: widget.notes,
      pages: widget.pages,
      subject: widget.subject,
      chapter: widget.chapter,
      style: style,
      focus: focus.trim(),
      language: language,
      subjectName: subject?['name']?.toString() ?? 'Study notes',
      chapterName: book.records[widget.chapter]?['name']?.toString() ?? '',
      nodeLimit: selectedNodeLimit,
    );
    if (acceptedJob && mounted) {
      Navigator.popUntil(context, (route) => route.isFirst);
    } else if (mounted) {
      setState(() {
        starting = false;
        error = 'Another notes task is already running.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final chunkCount = visualSummaryChunks(widget.pages).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Create Notes with AI')),
      body: PageBody([
        const TitleLine('Turn your source into study notes'),
        Text(
          'AskAgain extracts key ideas as note points. Each point includes a source page and a quote you can check.',
        ),
        Card(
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
                  '${widget.pages.length} selected pages • about $estimatedNodes notes • $estimatedRequests AI request${estimatedRequests == 1 ? '' : 's'}',
                ),
                if (chunkCount > 1)
                  Text(
                    'Long note plan: $chunkCount sections, then one combined set of notes.',
                  ),
                if (estimatedRequests > dailyGenerationRequestAllowance)
                  Text(
                    'This selection needs about $estimatedRequests requests, above the $dailyGenerationRequestAllowance-request daily limit. Select fewer pages to continue.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
        DropdownButtonFormField<String>(
          initialValue: style,
          decoration: InputDecoration(
            labelText: 'Notes layout',
            helperText: switch (style) {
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
          onChanged: starting
              ? null
              : (value) => setState(() => style = value!),
        ),
        DropdownButtonFormField<String>(
          initialValue: nodeCount,
          decoration: const InputDecoration(
            labelText: 'Number of notes',
            helperText: 'Auto estimates the amount from page count and readable text.',
          ),
          items: const [
            DropdownMenuItem(value: 'Auto', child: Text('Auto based on content')),
            DropdownMenuItem(value: '8', child: Text('Up to 8')),
            DropdownMenuItem(value: '15', child: Text('Up to 15')),
            DropdownMenuItem(value: '30', child: Text('Up to 30')),
            DropdownMenuItem(value: '50', child: Text('Up to 50')),
          ],
          onChanged: starting ? null : (value) => setState(() => nodeCount = value!),
        ),
        TextField(
          enabled: !starting,
          controller: focusController,
          decoration: const InputDecoration(
            labelText: 'Topic focus (optional)',
            hintText: 'e.g. how a random forest makes a prediction',
          ),
          onChanged: (value) => focus = value,
        ),
        StudyLanguageSelector(
          value: language,
          label: 'Notes language',
          onChanged: (value) {
            if (!starting) setState(() => language = value);
          },
        ),
        if (starting)
          const LinearProgressIndicator()
        else
          FilledButton.icon(
            onPressed: estimatedRequests > dailyGenerationRequestAllowance
                ? null
                : create,
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Generate Notes'),
          ),
        const Text(
          'The daily AI request allowance applies. Requests already sent may still count if processing is interrupted.',
        ),
        if (error.isNotEmpty)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ]),
    );
  }
}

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
  late final titleController = TextEditingController(
    text: widget.summary.title,
  );
  late final takeawayController = TextEditingController(
    text: widget.summary.takeaway,
  );
  late String chapter = widget.chapter;
  late final points = [
    for (final node in widget.summary.nodes) _NotePointDraft.fromNode(node),
  ];
  final picker = ImagePicker();
  bool saving = false;
  bool dirty = false;
  String error = '';

  @override
  void dispose() {
    titleController.dispose();
    takeawayController.dispose();
    for (final point in points) {
      point.dispose();
    }
    super.dispose();
  }

  void addPoint() => setState(() {
    dirty = true;
    points.add(_NotePointDraft.empty());
  });

  Future<void> addImage(int index, ImageSource source) async {
    try {
      final image = await picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 75,
      );
      if (image == null || !mounted) return;
      final bytes = await image.readAsBytes();
      setState(() {
        dirty = true;
        points[index]
          ..pendingBytes = bytes
          ..contentType = image.mimeType ?? 'image/jpeg';
        error = '';
      });
    } catch (e) {
      if (mounted) setState(() => error = 'Could not add that image: $e');
    }
  }

  Future<void> save() async {
    if (saving) return;
    final title = titleController.text.trim();
    if (title.isEmpty) {
      setState(() => error = 'Add a title before saving.');
      return;
    }
    setState(() {
      saving = true;
      error = '';
    });
    final old = widget.existingRecord;
    final noteId = old?['id']?.toString() ?? newId();
    final book = context.book;
    final nodes = <VisualSummaryNode>[];
    final newPaths = <String>[];
    final navigator = Navigator.of(context);
    try {
      for (final point in points) {
        final label = point.label.text.trim();
        final detail = point.detail.text.trim();
        if (label.isEmpty && detail.isEmpty) continue;
        if (label.isEmpty || detail.isEmpty) {
          setState(() {
            saving = false;
            error = 'Fill in both the point title and explanation, or remove the point.';
          });
          return;
        }
        String? imagePath = point.imagePath;
        String? imageData = point.imageData;
        if (point.pendingBytes != null) {
          final image = await NoteImageStore.save(
            book: book,
            noteId: noteId,
            pointId: '${point.id}-${DateTime.now().microsecondsSinceEpoch}',
            bytes: point.pendingBytes!,
            contentType: point.contentType,
          );
          imagePath = image.path;
          imageData = image.data;
          if (imagePath != null) newPaths.add(imagePath);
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
      if (nodes.isEmpty) {
        setState(() {
          saving = false;
          error = 'Add at least one note point before saving.';
        });
        return;
      }
      final nodeLabels = nodes.map((node) => node.label).toSet();
      final links = widget.summary.links
          .where(
            (link) =>
                nodeLabels.contains(link.from) && nodeLabels.contains(link.to),
          )
          .toList();
      final row = <String, dynamic>{
        ...?old,
        'id': noteId,
        'kind': 'studyNote',
        'sourceType': widget.manual ? 'manual' : 'ai',
        'subject': widget.subject,
        'chapter': chapter,
        'document': widget.manual ? title : widget.sourceName,
        'sourceFingerprint': widget.sourceFingerprint,
        'focus': widget.focus,
        'sourcePages': widget.sourcePages,
        'style': widget.manual ? 'Manual' : widget.summary.style,
        'title': title,
        'takeaway': takeawayController.text.trim(),
        'nodes': [for (final node in nodes) node.toMap()],
        'links': [for (final link in links) link.toMap()],
        'createdAt':
            old?['createdAt'] ?? DateTime.now().toUtc().toIso8601String(),
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      };
      await book.save(row);
      final keepPaths = nodes
          .map((node) => node.imagePath)
          .whereType<String>()
          .toSet();
      final oldNodes = (old?['nodes'] as List? ?? const [])
          .whereType<Map>()
          .map(VisualSummaryNode.fromMap);
      for (final oldPath
          in oldNodes.map((node) => node.imagePath).whereType<String>()) {
        if (!keepPaths.contains(oldPath)) {
          try {
            await NoteImageStore.delete(oldPath);
          } catch (_) {}
        }
      }
      if (mounted) navigator.pop(row);
    } catch (e) {
      for (final path in newPaths) {
        try {
          await NoteImageStore.delete(path);
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          saving = false;
          error = e.toString();
        });
      }
    }
  }

  Future<void> discardDraft() async {
    if (!await confirm(
      context,
      widget.existingRecord != null
          ? 'Discard changes?'
          : widget.manual
          ? 'Discard notes?'
          : 'Discard generated notes?',
      'This will remove the notes draft and your unsaved changes. Your source file will not be deleted.',
    )) {
      return;
    }
    if (!mounted) return;
    if (!widget.manual && widget.existingRecord == null) {
      VisualNotesJob.instance.dismiss();
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existingRecord != null;
    final needsConfirmation = dirty || (!widget.manual && !editing);
    return PopScope(
      canPop: !saving && !needsConfirmation,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || saving) return;
        if (needsConfirmation) {
          discardDraft();
        } else {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.manual
              ? editing
                    ? 'Edit Notes'
                    : 'Create Notes Manually'
              : editing
              ? 'Edit Notes'
              : 'Review AI Notes',
        ),
      ),
      body: PageBody([
        TextField(
          controller: titleController,
          enabled: !saving,
          maxLength: 100,
          decoration: const InputDecoration(labelText: 'Notes title'),
          onChanged: (_) => setState(() => dirty = true),
        ),
        ChapterSelector(
          subject: widget.subject,
          value: chapter,
          onChanged: (value) => setState(() {
            chapter = value;
            dirty = true;
          }),
        ),
        if (!widget.manual)
          TextField(
            controller: takeawayController,
            enabled: !saving,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Main takeaway (optional)',
            ),
            onChanged: (_) => setState(() => dirty = true),
          ),
        const TitleLine('Note points'),
        for (var index = 0; index < points.length; index++)
          _notePointCard(index),
        OutlinedButton.icon(
          onPressed: saving || points.length >= 80 ? null : addPoint,
          icon: const Icon(Icons.add),
          label: const Text('Add note point'),
        ),
        OutlinedButton.icon(
          onPressed: saving
              ? null
              : editing && !dirty
              ? () => Navigator.pop(context)
              : discardDraft,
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
          onPressed: saving ? null : save,
          icon: const Icon(Icons.bookmark_add_outlined),
          label: Text(saving ? 'Saving…' : 'Save and Read as Flashcards'),
        ),
        if (error.isNotEmpty)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ]),
      ),
    );
  }

  Widget _notePointCard(int index) {
    final point = points[index];
    final hasImage =
        point.pendingBytes != null ||
        point.imagePath != null ||
        point.imageData != null;
    return Card(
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
              onPressed: saving
                      ? null
                      : () => setState(() {
                          dirty = true;
                          points.removeAt(index).dispose();
                        }),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            TextField(
              controller: point.label,
              enabled: !saving,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Point title'),
              onChanged: (_) => setState(() => dirty = true),
            ),
            TextField(
              controller: point.frontQuestion,
              enabled: !saving,
              maxLength: 180,
              decoration: const InputDecoration(
                labelText: 'Flashcard question (front)',
                hintText: 'Ask a clear question about this point',
              ),
              onChanged: (_) => setState(() => dirty = true),
            ),
            TextField(
              controller: point.detail,
              enabled: !saving,
              maxLines: 3,
              maxLength: 1000,
              decoration: const InputDecoration(labelText: 'Explanation'),
              onChanged: (_) => setState(() => dirty = true),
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
            if (hasImage) ...[
              const SizedBox(height: 8),
              NoteAttachedImage(
                path: point.imagePath,
                data: point.imageData,
                previewBytes: point.pendingBytes,
              ),
              TextButton.icon(
                onPressed: saving
                    ? null
                    : () => setState(() {
                        dirty = true;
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
                  onPressed: saving
                      ? null
                      : () => addImage(index, ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(hasImage ? 'Replace photo' : 'Add photo'),
                ),
                OutlinedButton.icon(
                  onPressed: saving
                      ? null
                      : () => addImage(index, ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Take photo'),
                ),
              ],
            ),
          ],
        ),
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

class VisualNotesLibraryPage extends StatelessWidget {
  const VisualNotesLibraryPage({
    super.key,
    required this.subject,
    this.chapter,
  });
  final String subject;
  final String? chapter;

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final rows =
        [...book.rows('studyNote'), ...book.rows('visualSummary')].where((row) {
          if (row['subject'] != subject) return false;
          if (chapter != null && row['chapter'] != chapter) return false;
          return true;
        }).toList()..sort(
          (a, b) => (b['updatedAt'] ?? b['createdAt'] ?? '')
              .toString()
              .compareTo((a['updatedAt'] ?? a['createdAt'] ?? '').toString()),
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
              for (final row in rows)
                Card(
                  child: ListTile(
                    leading: Icon(
                      row['sourceType'] == 'manual'
                          ? Icons.edit_note_outlined
                          : Icons.auto_awesome,
                    ),
                    title: Text(row['title']?.toString() ?? 'Study notes'),
                    subtitle: Text(
                      row['sourceType'] == 'manual'
                          ? 'Manual notes • ${book.records[row['chapter']]?['name'] ?? 'Unassigned chapter'}'
                          : 'From ${row['document'] ?? 'notes'} • ${book.records[row['chapter']]?['name'] ?? 'Unassigned chapter'}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Edit notes',
                          onPressed: () => _edit(context, row, subject),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Delete notes',
                          onPressed: () => _delete(context, row),
                          icon: const Icon(Icons.delete_outline),
                        ),
                        IconButton(
                          tooltip: 'Read notes',
                          onPressed: () =>
                              context.open(NoteFlashcardsPage(note: row)),
                          icon: const Icon(Icons.play_circle_outline),
                        ),
                      ],
                    ),
                    onTap: () => context.open(NoteFlashcardsPage(note: row)),
                  ),
                ),
      ]),
    );
  }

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
    if (!await confirm(
      context,
      'Delete saved notes?',
      '“${row['title'] ?? 'Study notes'}” and its note points will be removed.',
    )) {
      return;
    }
    if (!context.mounted) return;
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
    } catch (e) {
      if (context.mounted) context.message(e);
    }
  }
}
