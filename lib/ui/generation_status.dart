import 'package:material_ui/material_ui.dart';

import '../services/generation_job.dart';
import 'review_page.dart';

/// Displays the current question-generation job and lets the user manage it.
class GenerationStatusAction extends StatelessWidget {
  const GenerationStatusAction({super.key});

  // --- Actions ---

  void _showStatusDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AnimatedBuilder(
        animation: GenerationJob.instance,
        builder: (dialogContext, _) {
          final job = GenerationJob.instance;
          return AlertDialog(
            title: Text(
              job.running ? 'Creating Questions' : 'Generation Status',
            ),
            content: SingleChildScrollView(
              child: Column(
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
            ),
            actions: _buildDialogActions(context, dialogContext, job),
          );
        },
      ),
    );
  }

  // --- UI Builders ---

  Widget _buildStatusIcon(GenerationJob job) {
    final iconData = job.error != null
        ? Icons.error_outline
        : job.resultId != null
        ? Icons.check_circle_outline
        : Icons.auto_awesome;

    return Stack(
      alignment: Alignment.center,
      children: [
        Icon(iconData),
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
    );
  }

  List<Widget> _buildDialogActions(
    BuildContext parentContext,
    BuildContext dialogContext,
    GenerationJob job,
  ) {
    return [
      if (job.running && job.stage != 'Saving question set…')
        TextButton(
          onPressed: job.cancelling
              ? null
              : () {
                  job.cancel();
                  Navigator.pop(dialogContext);
                },
          child: const Text('Cancel'),
        ),
      if (!job.running && job.error != null)
        TextButton(
          onPressed: () {
            job.cancel();
            Navigator.pop(dialogContext);
          },
          child: const Text('Cancel'),
        ),
      OutlinedButton(
        onPressed: () => Navigator.pop(dialogContext),
        child: const Text('Close'),
      ),
      if (job.error != null)
        TextButton(
          onPressed: job.coolingDown
              ? null
              : () {
                  job.retry();
                  Navigator.pop(dialogContext);
                },
          child: const Text('Retry'),
        ),
      if (job.resultId != null)
        FilledButton(
          onPressed: () {
            final resultId = job.resultId;
            job.dismiss();
            Navigator.pop(dialogContext);
            if (resultId != null && parentContext.mounted) {
              Navigator.push(
                parentContext,
                MaterialPageRoute(builder: (_) => ReviewPage(id: resultId)),
              );
            }
          },
          child: const Text('Review Questions'),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: GenerationJob.instance,
      builder: (context, _) {
        final job = GenerationJob.instance;
        if (!job.visible) return const SizedBox.shrink();

        return IconButton(
          tooltip: job.running ? 'Generation progress' : 'Generation result',
          icon: _buildStatusIcon(job),
          onPressed: () => _showStatusDialog(context),
        );
      },
    );
  }
}
