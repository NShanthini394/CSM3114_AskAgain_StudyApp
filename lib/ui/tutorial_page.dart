import 'package:material_ui/material_ui.dart';

import 'common.dart';

/// Multi-step onboarding walkthrough introducing subjects, question creation,
/// practice modes, and spaced-repetition progress tracking.
class TutorialPage extends StatefulWidget {
  const TutorialPage({super.key, this.replay = false});

  final bool replay;

  @override
  State<TutorialPage> createState() => _TutorialPageState();
}

class _TutorialStep {
  const _TutorialStep(this.icon, this.title, this.description, this.tip);

  final IconData icon;
  final String title;
  final String description;
  final String tip;
}

class _TutorialPageState extends State<TutorialPage> {
  static const _steps = [
    _TutorialStep(
      Icons.folder_outlined,
      'Organize Your Subjects',
      'Create a subject, then add chapters and questions. Your subject folders are available from Home and Subjects.',
      'Start in the Subjects tab to add your first subject.',
    ),
    _TutorialStep(
      Icons.note_add_outlined,
      'Create Study Questions',
      'Write a question yourself, upload readable PDF notes, or paste notes for AI question drafts. Review and edit every generated answer before finalizing.',
      'AI requests have daily limits. You can always add questions manually.',
    ),
    _TutorialStep(
      Icons.style_outlined,
      'Practice Your Way',
      'Use Learn & Recall flashcards or choose written answers, fill in the blanks, or matching. Open a subject to practise its questions.',
      'Check the source shown with generated questions when reviewing.',
    ),
    _TutorialStep(
      Icons.insights_outlined,
      'Review and See Progress',
      'Start today’s due revision from Home or Revision. Rate what you remember so AskAgain can schedule future reviews, then check Progress for areas needing attention.',
      'You can add exam goals and turn on daily reminders in Settings.',
    ),
  ];

  static const _pageDuration = Duration(milliseconds: 260);

  final _pageController = PageController();
  int _index = 0;
  bool _finishing = false;

  // --- Lifecycle ---

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  // --- Actions ---

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    try {
      await context.book.completeTutorial();
      if (widget.replay && mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() => _finishing = false);
        context.message(error);
      }
    }
  }

  void _next() {
    if (_index == _steps.length - 1) {
      _finish();
    } else {
      _pageController.nextPage(
        duration: _pageDuration,
        curve: Curves.easeInOut,
      );
    }
  }

  void _previous() {
    _pageController.previousPage(
      duration: _pageDuration,
      curve: Curves.easeInOut,
    );
  }

  // --- UI Builders ---

  Widget _buildStepPage(BuildContext context, int position) {
    final step = _steps[position];
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 32),
              Center(
                child: Container(
                  width: 128,
                  height: 128,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(32),
                  ),
                  child: Icon(
                    step.icon,
                    size: 68,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: 40),
              Text(
                'Step ${position + 1} of ${_steps.length}',
                style: textTheme.labelLarge?.copyWith(color: scheme.primary),
              ),
              const SizedBox(height: 12),
              Text(
                step.title,
                style: textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              Text(step.description, style: textTheme.bodyLarge),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.lightbulb_outline, color: scheme.primary),
                      const SizedBox(width: 12),
                      Expanded(child: Text(step.tip)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomControls() => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _index == 0 || _finishing ? null : _previous,
                child: const Text('Back'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _finishing ? null : _next,
                child: Text(
                  _index == _steps.length - 1 ? 'Start Learning' : 'Next',
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Getting Started'),
      actions: [
        TextButton(
          onPressed: _finishing ? null : _finish,
          child: const Text('Skip'),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: LinearProgressIndicator(
              value: (_index + 1) / _steps.length,
              minHeight: 6,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: _steps.length,
              onPageChanged: (value) => setState(() => _index = value),
              itemBuilder: _buildStepPage,
            ),
          ),
          _buildBottomControls(),
        ],
      ),
    ),
  );
}
