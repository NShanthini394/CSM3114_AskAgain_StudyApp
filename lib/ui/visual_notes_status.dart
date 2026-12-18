import 'package:material_ui/material_ui.dart';

import '../data/notebook.dart';
import '../data/visual_summary.dart';
import '../services/visual_notes_job.dart';
import 'common.dart';
import 'note_flashcards_page.dart';
import 'visual_notes_page.dart';

class VisualNotesStatusAction extends StatelessWidget {
  const VisualNotesStatusAction({super.key});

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

  void _showStatus(BuildContext context, VisualNotesJob job) {
    showDialog<void>(
      context: context,
      builder: (dialog) => AnimatedBuilder(
        animation: job,
        builder: (dialog, _) => AlertDialog(
          title: Text(
            job.running
                ? 'Creating Notes'
                : job.result != null
                ? 'Notes Ready'
                : 'Notes Status',
          ),
          content: Column(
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
              if (!job.running && job.partialResult != null && job.result == null) ...[
                const SizedBox(height: 16),
                Text(
                  '${job.partialResult!.nodes.length} note points are available from completed sections.',
                ),
              ],
            ],
          ),
          actions: [
            if (job.running && !job.cancelling)
              TextButton(
                onPressed: () {
                  job.cancel();
                  Navigator.pop(dialog);
                },
                child: const Text('Cancel'),
              ),
            if (job.canRetry || job.error != null)
              _errorActions(dialog, job)
            else ...[
              OutlinedButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Close'),
              ),
            ],
            if (job.result != null)
              FilledButton(
                onPressed: () => _review(context, dialog, job, job.result!),
                child: const Text('Review Generated Notes'),
              ),
            if (job.result == null && job.partialResult != null)
              FilledButton(
                onPressed: () => _review(context, dialog, job, job.partialResult!),
                child: const Text('Review Partial Notes'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _errorActions(BuildContext dialog, VisualNotesJob job) {
    final scheme = Theme.of(dialog).colorScheme;
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (job.canRetry)
                Expanded(
                  child: FilledButton(
                    onPressed: job.coolingDown
                        ? null
                        : () {
                            job.retry();
                            Navigator.pop(dialog);
                          },
                    child: Text(
                      job.coolingDown
                          ? 'Retry available later'
                          : 'Retry failed section',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              if (job.canRetry && job.error != null)
                const SizedBox(width: 12),
              if (job.error != null)
                Expanded(
                  child: OutlinedButton(
                    onPressed: job.running
                        ? null
                        : () {
                            job.discard();
                            Navigator.pop(dialog);
                          },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.error,
                      side: BorderSide(color: scheme.error),
                    ),
                    child: const Text('Discard'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _review(
    BuildContext context,
    BuildContext dialog,
    VisualNotesJob job,
    VisualSummary summary,
  ) async {
    Navigator.pop(dialog);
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
      if (job.result != null) job.dismiss();
      if (!context.mounted) return;
      await context.open<void>(NoteFlashcardsPage(note: saved));
    }
  }
}

class VisualNotesProgressCard extends StatelessWidget {
  const VisualNotesProgressCard({super.key});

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

  void _openStatus(BuildContext context) {
    // Use the app-bar action so both entry points show the same live status.
    const VisualNotesStatusAction()._showStatus(
      context,
      VisualNotesJob.instance,
    );
  }
}
