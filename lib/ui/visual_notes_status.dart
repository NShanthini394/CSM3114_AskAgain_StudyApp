import 'package:material_ui/material_ui.dart';

import '../data/notebook.dart';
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
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Close'),
            ),
            if (job.result != null)
              FilledButton(
                onPressed: () async {
                  final summary = job.result!;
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
                    job.dismiss();
                    if (!context.mounted) return;
                    await context.open<void>(NoteFlashcardsPage(note: saved));
                  }
                },
                child: const Text('Review Generated Notes'),
              ),
            if (job.error != null)
              TextButton(onPressed: job.dismiss, child: const Text('Dismiss')),
          ],
        ),
      ),
    );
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
                    job.result != null ? 'Review notes' : 'View progress',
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
