import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../services/generation_job.dart';
import '../services/visual_notes_job.dart';
import 'attention_page.dart';
import 'common.dart';
import 'create_notes_page.dart';
import 'exam_editor_page.dart';
import 'exams_page.dart';
import 'practice_page.dart';
import 'profile_page.dart';
import 'progress_page.dart';
import 'subject_folders.dart';
import 'subjects_page.dart';
import 'visual_notes_status.dart';

/// Main top-level shell hosting the Home, Subjects, Revision, and Progress tabs.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // --- Static Constants ---

  static const _tabTitles = ['AskAgain', 'Subjects', 'Revision', 'Progress'];

  // --- Fields ---

  int _tabIndex = 0;
  bool _isExitDialogOpen = false;
  bool _wasNotesRunning = false;

  // --- Lifecycle ---

  @override
  void initState() {
    super.initState();
    _wasNotesRunning = VisualNotesJob.instance.running;
    VisualNotesJob.instance.addListener(_returnHomeForNotesProgress);
  }

  @override
  void dispose() {
    VisualNotesJob.instance.removeListener(_returnHomeForNotesProgress);
    super.dispose();
  }

  // --- Actions ---

  void _returnHomeForNotesProgress() {
    final isRunning = VisualNotesJob.instance.running;
    final justStarted = isRunning && !_wasNotesRunning;
    _wasNotesRunning = isRunning;

    // Switch back to the Home tab when a visual-notes job starts so the progress card is visible.
    if (justStarted && _tabIndex != 0 && mounted) {
      setState(() => _tabIndex = 0);
    }
  }

  Future<void> _confirmExit() async {
    if (_isExitDialogOpen || !mounted) return;
    _isExitDialogOpen = true;

    final generationRunning =
        VisualNotesJob.instance.running || GenerationJob.instance.running;
    final shouldExit = await confirm(
      context,
      'Exit AskAgain?',
      generationRunning
          ? 'AI generation is still running. Exiting may interrupt it. Exit anyway?'
          : 'Are you sure you want to exit the app?',
    );
    _isExitDialogOpen = false;
    if (shouldExit && mounted) await SystemNavigator.pop();
  }

  Future<void> _handleCreateNotes(Notebook book) async {
    final subjects = book.rows('subject');
    String? subjectId;

    if (subjects.isEmpty) {
      final name = await input(context, 'Name your first subject');
      if (name == null) return;

      subjectId = newId();
      try {
        await book.save({'id': subjectId, 'kind': 'subject', 'name': name});
      } catch (error) {
        if (mounted) context.message(error);
        return;
      }
    } else {
      subjectId = await _pickSubjectForNotes(subjects);
    }

    if (mounted && subjectId != null) {
      await context.open(CreateNotesPage(subject: subjectId));
    }
  }

  Future<String?> _pickSubjectForNotes(List<StudyRecord> subjects) {
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        var selectedId = subjects.first['id'] as String;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Choose a subject'),
            content: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: selectedId,
              items: [
                for (final subject in subjects)
                  DropdownMenuItem(
                    value: subject['id'] as String,
                    child: Text(
                      subject['name']?.toString() ?? 'Subject',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setDialogState(() => selectedId = value);
                }
              },
              decoration: const InputDecoration(labelText: 'Subject'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, selectedId),
                child: const Text('Continue'),
              ),
            ],
          ),
        );
      },
    );
  }

  // --- UI Builders ---

  Widget _buildTodayRevisionCard(BuildContext context, Notebook book) {
    final dueCount = book.due.length;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Today’s Revision'),
          const SizedBox(height: 12),
          TitleLine(
            '$dueCount ${dueCount == 1 ? 'Question' : 'Questions'} Due',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: book.due.isEmpty
                ? null
                : () => context.open(const PracticePage(dueOnly: true)),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Start Revision'),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildUpcomingExamsSection(BuildContext context, Notebook book) {
    final todayIso = today();
    final upcomingExams =
        book
            .rows('exam')
            .where((exam) => exam['date'].compareTo(todayIso) >= 0)
            .toList()
          ..sort((a, b) => a['date'].compareTo(b['date']));

    return [
      const TitleLine('Upcoming Exams'),
      if (upcomingExams.isEmpty)
        TextButton(
          onPressed: () => context.open(const ExamsPage()),
          child: const Text('Add an exam goal'),
        ),
      for (final exam in upcomingExams)
        ListTile(
          leading: const Icon(Icons.event),
          title: Text(exam['name']),
          subtitle: Text(
            '${book.records[exam['subject']]?['name'] ?? 'Subject'} • ${examDate(exam['date'])}',
          ),
          onTap: () => context.open(const ExamsPage()),
        ),
    ];
  }

  Widget _buildHomeTab(BuildContext context, Notebook book) {
    final subjects = book.rows('subject');
    return PageBody([
      const VisualNotesProgressCard(),
      _buildTodayRevisionCard(context, book),
      OutlinedButton.icon(
        onPressed: () => _handleCreateNotes(book),
        icon: const Icon(Icons.auto_awesome),
        label: const Text('Create Notes'),
      ),
      const TitleLine('Your Subjects'),
      SubjectFolders(
        subjects: subjects,
        onOpen: (subject) => context.open(SubjectPage(id: subject['id'])),
      ),
      if (subjects.isEmpty)
        const Text(
          'Add your first subject to organise notes and revision questions.',
        ),
      ..._buildUpcomingExamsSection(context, book),
    ]);
  }

  Widget _buildRevisionTab(BuildContext context, Notebook book) {
    return PageBody([
      const TitleLine('Revision Queue'),
      Text('${book.due.length} questions due today'),
      FilledButton(
        onPressed: () => context.open(const PracticePage(dueOnly: true)),
        child: const Text('Open Revision'),
      ),
      const NeedsAttentionSection(),
      const TitleLine('Revise by Subject'),
      SubjectFolders(
        subjects: book.rows('subject'),
        onOpen: (subject) => context.open(PracticePage(subject: subject['id'])),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_tabTitles[_tabIndex]),
          actions: [
            const VisualNotesStatusAction(),
            IconButton(
              tooltip: 'Exams',
              onPressed: () => context.open(const ExamsPage()),
              icon: const Icon(Icons.event_outlined),
            ),
            IconButton(
              tooltip: 'Profile and settings',
              onPressed: () => context.open(const ProfilePage()),
              icon: const Icon(Icons.account_circle_outlined),
            ),
          ],
        ),
        body: switch (_tabIndex) {
          1 => const SubjectsPage(),
          2 => _buildRevisionTab(context, book),
          3 => const ProgressPage(),
          _ => _buildHomeTab(context, book),
        },
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (value) => setState(() => _tabIndex = value),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              label: 'Subjects',
            ),
            NavigationDestination(icon: Icon(Icons.replay), label: 'Revision'),
            NavigationDestination(
              icon: Icon(Icons.insights),
              label: 'Progress',
            ),
          ],
        ),
      ),
    );
  }
}
