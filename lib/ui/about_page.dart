import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'common.dart';

/// Displays app version, purpose, academic credits, and open-source licenses.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  // --- UI Builders ---

  Widget _buildVersionInfo() {
    return Center(
      child: FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (_, snapshot) => Text(
          snapshot.hasData
              ? 'Version ${snapshot.data!.version} (${snapshot.data!.buildNumber})'
              : 'Version information unavailable',
        ),
      ),
    );
  }

  List<Widget> _buildSection(String heading, String body) {
    return [TitleLine(heading), Text(body)];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About AskAgain')),
      body: PageBody([
        const Center(child: Icon(Icons.menu_book_rounded, size: 72)),
        const Center(child: TitleLine('AskAgain')),
        _buildVersionInfo(),
        ..._buildSection(
          'About the App',
          'AskAgain helps university learners remember course material through active recall and spaced revision. It supports UN Sustainable Development Goal 4: Quality Education.',
        ),
        ..._buildSection(
          'Study Features',
          'Create study notes manually or from readable PDFs and pasted notes. Add optional photos to note points, then read each point as a flashcard. Read & Learn and Practice remain available for saved questions.',
        ),
        ..._buildSection(
          'Academic Project',
          'Developed by Shanthini Nadeson for CSM3114 Framework Based Mobile Application Development, Fakulti Sains Komputer dan Matematik (FSKM), Universiti Malaysia Terengganu (UMT).',
        ),
        ..._buildSection(
          'Built With',
          'Flutter, Dart, Provider, Firebase Authentication, Cloud Firestore and Firebase AI Logic.',
        ),
        OutlinedButton.icon(
          onPressed: () =>
              showLicensePage(context: context, applicationName: 'AskAgain'),
          icon: const Icon(Icons.info_outline),
          label: const Text('Third-Party Packages & Licenses'),
        ),
        ..._buildSection(
          'Study Accuracy',
          'Check generated answers and extracted notes against your official course materials before studying from them.',
        ),
      ]),
    );
  }
}
