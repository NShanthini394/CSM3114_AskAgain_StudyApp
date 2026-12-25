import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notebook.dart';
import '../data/study_content.dart';
import 'common.dart';

/// Lists all completed revision sessions in reverse chronological order.
class RevisionHistoryPage extends StatelessWidget {
  const RevisionHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final sessions = revisionSessions(book.rows('attempt'));

    return Scaffold(
      appBar: AppBar(title: const Text('Revision History')),
      body: PageBody([
        if (sessions.isEmpty)
          const Text('Completed practice will appear here.'),
        for (final session in sessions) SessionTile(session: session),
      ]),
    );
  }
}

/// Summary card for a single revision session that opens [SessionDetailsPage].
class SessionTile extends StatelessWidget {
  const SessionTile({super.key, required this.session});

  final StudyRecord session;

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final attempts = session['attempts'] as List;
    final subject =
        book.records[session['subject']]?['name'] ?? 'Deleted subject';
    final chapter = book.records[session['chapter']]?['name'];
    final timestamp = DateTime.tryParse(session['timestamp'])?.toLocal();
    final formattedTime = timestamp == null
        ? ''
        : timestamp.toString().substring(0, 16);
    final activityLabel = attempts.first['activity'] == 'recall'
        ? 'Learn & Recall'
        : 'Practice';

    return Card(
      child: ListTile(
        title: Text('$subject${chapter == null ? '' : ' • $chapter'}'),
        subtitle: Text(
          '$formattedTime\n$activityLabel • ${attempts.length} reviewed • ${session['needsPractice']} need practice',
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.open(SessionDetailsPage(session: session)),
      ),
    );
  }
}

/// Displays every question attempt recorded during a completed revision session.
class SessionDetailsPage extends StatelessWidget {
  const SessionDetailsPage({super.key, required this.session});

  final StudyRecord session;

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();

    return Scaffold(
      appBar: AppBar(title: const Text('Session Details')),
      body: PageBody([
        for (final attempt in session['attempts'])
          Card(
            child: ExpansionTile(
              title: Text(
                attempt['prompt'] ??
                    book.records[attempt['question']]?['studyPrompt'] ??
                    book.records[attempt['question']]?['prompt'] ??
                    'Deleted question',
              ),
              subtitle: Text(ratings[attempt['rating']]),
              childrenPadding: const EdgeInsets.all(16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your Response',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SelectableText(
                  (attempt['response'] ?? '').isEmpty
                      ? 'No answer recorded'
                      : attempt['response'],
                ),
                if ((attempt['mistake'] ?? '') != '')
                  Text('Difficulty: ${attempt['mistake']}'),
              ],
            ),
          ),
      ]),
    );
  }
}
