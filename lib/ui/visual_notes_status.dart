import 'package:material_ui/material_ui.dart';

import '../data/notebook.dart';
import '../data/visual_summary.dart';
import '../services/visual_notes_job.dart';
import 'common.dart';
import 'note_flashcards_page.dart';
import 'visual_notes_page.dart';

/// App-bar icon button that displays live AI note-generation progress and opens
/// a status dialog to review, retry, cancel, or discard the job.
class VisualNotesStatusAction extends StatelessWidget {
  const VisualNotesStatusAction({super.key});

  // --- Actions ---

  void _showStatus(BuildContext context, VisualNotesJob job) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AnimatedBuilder(
        animation: job,
        builder: (dialogContext, _) => AlertDialog(
          title: Text(
            job.running
                ? 'Creating Notes'
                : job.result != null
                ? 'Notes Ready'
                : 'Notes Status',
          ),
          content: _buildDialogContent(job),
          actions: _buildDialogActions(context, dialogContext, job),
        ),
      ),
    );
  }

  Future<void> _review(
    BuildContext context,
    BuildContext dialogContext,
    VisualNotesJob job,
    VisualSummary summary,
  ) async {
    Navigator.pop(dialogContext);
    final saved = await context.open<StudyRecord>(
      VisualNotesEditorPage(
        summary: summary,
        subject: job.subject!,
        chapter: job.chapter!,
        sourceName: job.sourceName!,
        sourceFingerprint: job.sourceFingerprint!,
        focus: job.focus ?? '',
        sourcePages: job.sourcePages,
        manual: false,
      ),
    );
    if (saved != null) {
      if (job.result != null || job.partialResult != null) job.dismiss();
      if (!context.mounted) return;
      await context.open<void>(NoteFlashcardsPage(note: saved));
    }
  }

  // --- UI Builders ---

  Widget _buildDialogContent(VisualNotesJob job) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(job.stage),
        const SizedBox(height: 16),
        LinearProgressIndicator(value: job.progress),
        const SizedBox(height: 8),
        Text(
          job.totalRequests == 0
              ? 'Preparing…'
              : '${job.completedRequests} of ${job.totalRequests} requests complete',
        ),
        if (job.error != null) ...[
          const SizedBox(height: 16),
          Text(job.error!),
          if (job.retryMessage != null) ...[
            const SizedBox(height: 8),
            Text(job.retryMessage!),
          ],
        ],
        if (!job.running &&
            job.partialResult != null &&
            job.result == null) ...[
          const SizedBox(height: 16),
          Text(
            '${job.partialResult!.nodes.length} note points are available from completed sections.',
          ),
        ],
      ],
    ),
  );

  List<Widget> _buildDialogActions(
    BuildContext context,
    BuildContext dialogContext,
    VisualNotesJob job,
  ) => [
    if (job.running && !job.cancelling)
      TextButton(
        onPressed: () {
          job.cancel();
          Navigator.pop(dialogContext);
        },
        child: const Text('Cancel'),
      ),
    if (job.canRetry || job.error != null)
      _buildErrorActions(dialogContext, job)
    else ...[
      if (!job.running && job.result == null)
        TextButton(
          onPressed: () {
            job.discard();
            Navigator.pop(dialogContext);
          },
          child: const Text('Discard'),
        ),
      OutlinedButton(
        onPressed: () => Navigator.pop(dialogContext),
        child: const Text('Close'),
      ),
    ],
    if (job.result != null)
      FilledButton(
        onPressed: () => _review(context, dialogContext, job, job.result!),
        child: const Text('Review Generated Notes'),
      ),
    if (job.result == null && job.partialResult != null)
      FilledButton(
        onPressed: () =>
            _review(context, dialogContext, job, job.partialResult!),
        child: const Text('Review Partial Notes'),
      ),
  ];

  Widget _buildErrorActions(BuildContext dialogContext, VisualNotesJob job) {
    final scheme = Theme.of(dialogContext).colorScheme;
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              if (job.canRetry)
                FilledButton(
                  onPressed: job.coolingDown
                      ? null
                      : () {
                          job.retry();
                          Navigator.pop(dialogContext);
                        },
                  child: Text(
                    job.coolingDown
                        ? 'Retry available later'
                        : 'Retry failed section',
                    textAlign: TextAlign.center,
                  ),
                ),
              if (job.error != null)
                OutlinedButton(
                  onPressed: job.running
                      ? null
                      : () {
                          job.discard();
                          Navigator.pop(dialogContext);
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                    side: BorderSide(color: scheme.error),
                  ),
                  child: const Text('Discard'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: VisualNotesJob.instance,
    builder: (context, _) {
      final job = VisualNotesJob.instance;
      if (!job.visible) return const SizedBox.shrink();

      return IconButton(
        tooltip: job.running ? 'Notes progress' : 'Notes result',
        icon: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              job.error != null
                  ? Icons.error_outline
                  : job.result != null
                  ? Icons.check_circle_outline
                  : Icons.auto_awesome,
            ),
            if (job.running)
              SizedBox(
                width: 31,
                height: 31,
                child: CircularProgressIndicator(
                  value: job.progress,
                  strokeWidth: 2,
                ),
              ),
          ],
        ),
        onPressed: () => _showStatus(context, job),
      );
    },
  );
}

/// Home-screen card summarizing the active or completed AI visual-notes job.
class VisualNotesProgressCard extends StatelessWidget {
  const VisualNotesProgressCard({super.key});

  void _openStatus(BuildContext context) {
    // Use the app-bar action so both entry points show the same live status.
    const VisualNotesStatusAction()._showStatus(
      context,
      VisualNotesJob.instance,
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: VisualNotesJob.instance,
    builder: (context, _) {
      final job = VisualNotesJob.instance;
      if (!job.visible) return const SizedBox.shrink();

      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TitleLine('Creating Notes'),
              const SizedBox(height: 8),
              Text(job.stage),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: job.progress),
              const SizedBox(height: 8),
              if (job.running)
                Text(
                  job.totalRequests == 0
                      ? 'Preparing…'
                      : '${job.completedRequests} of ${job.totalRequests} requests complete',
                ),
              if (job.error != null) Text(job.error!),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => _openStatus(context),
                  child: Text(
                    job.result != null
                        ? 'Review notes'
                        : job.partialResult != null
                        ? 'Review partial notes'
                        : 'View progress',
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
