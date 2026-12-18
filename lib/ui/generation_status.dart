import 'package:material_ui/material_ui.dart';

import '../services/generation_job.dart';

/// Displays the current question-generation job and lets the user manage it.
class GenerationStatusAction extends StatelessWidget {
  const GenerationStatusAction({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: GenerationJob.instance,
    builder: (context, _) {
      final job = GenerationJob.instance;
      if (!job.visible) return const SizedBox.shrink();
      return IconButton(
        tooltip: job.running ? 'Generation progress' : 'Generation result',
        icon: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              job.error != null
                  ? Icons.error_outline
                  : job.resultId != null
                  ? Icons.check_circle_outline
                  : Icons.auto_awesome,
            ),
            if (job.running)
              SizedBox(
                width: 31,
                height: 31,
                child: CircularProgressIndicator(value: job.progress, strokeWidth: 2),
              ),
          ],
        ),
        onPressed: () => _showStatus(context),
      );
    },
  );

  void _showStatus(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialog) => AnimatedBuilder(
        animation: GenerationJob.instance,
        builder: (dialog, _) {
          final job = GenerationJob.instance;
          return AlertDialog(
            title: Text(job.running ? 'Creating Questions' : 'Generation Status'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(job.stage),
                const SizedBox(height: 16),
                LinearProgressIndicator(value: job.progress),
                if (job.error != null) ...[
                  const SizedBox(height: 16),
                  Text(job.error!),
                ],
              ],
            ),
            actions: [
              if (job.running && job.stage != 'Saving question set…')
                TextButton(
                  onPressed: job.cancelling
                      ? null
                      : () {
                          job.cancel();
                          Navigator.pop(dialog);
                        },
                  child: const Text('Cancel'),
                ),
              if (!job.running && job.error != null)
                TextButton(
                  onPressed: () {
                    job.cancel();
                    Navigator.pop(dialog);
                  },
                  child: const Text('Cancel'),
                ),
              OutlinedButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Close'),
              ),
              if (job.error != null)
                TextButton(
                  onPressed: job.coolingDown
                      ? null
                      : () {
                          job.retry();
                          Navigator.pop(dialog);
                        },
                  child: const Text('Retry'),
                ),
              if (job.resultId != null)
                FilledButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: const Text('Review Questions'),
                ),
            ],
          );
        },
      ),
    );
  }
}
