import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/notebook.dart';
import 'services/font_licenses.dart';
import 'services/reminders.dart';
import 'ui/app_theme.dart';
import 'ui/auth_page.dart';
import 'ui/home_page.dart';
import 'ui/practice_page.dart';
import 'ui/profile_setup_page.dart';
import 'ui/splash_page.dart';
import 'ui/study_text_scaler.dart';
import 'ui/tutorial_page.dart';

/// Root navigator key used by reminder notifications to open due practice.
final navigation = GlobalKey<NavigatorState>();

/// Application entry point.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  runApp(const StartupApp());
}

/// Bootstraps the notebook and local reminders behind a brief splash screen.
class StartupApp extends StatefulWidget {
  const StartupApp({super.key});

  @override
  State<StartupApp> createState() => _StartupAppState();
}

class _StartupAppState extends State<StartupApp> {
  static const _minimumSplashDuration = Duration(milliseconds: 1100);

  late Future<Notebook> startup = openNotebook();
  bool openRevision = false;
  bool _openingDuePractice = false;

  // --- Startup & Notification Routing ---

  /// Opens the notebook and initializes reminder notifications while enforcing
  /// a minimum splash display duration for a smooth startup transition.
  Future<Notebook> openNotebook() async {
    final startedAt = DateTime.now();
    try {
      final notebook = await Notebook.open();
      try {
        await Reminders.init(() => _openDuePractice(notebook));
        if (notebook.active) {
          await Reminders.refresh(notebook);
        }
      } catch (error, stack) {
        // Students must retain access to their notebook if reminder setup fails.
        debugPrint('Reminder setup failed: $error\n$stack');
      }
      return notebook;
    } finally {
      final elapsed = DateTime.now().difference(startedAt);
      final remaining = _minimumSplashDuration - elapsed;
      if (remaining > Duration.zero) {
        await Future<void>.delayed(remaining);
      }
    }
  }

  /// Navigates to due-only practice when triggered by a reminder notification.
  void _openDuePractice(Notebook notebook) {
    if (!notebook.active ||
        !notebook.profileComplete ||
        !notebook.tutorialComplete) {
      return;
    }
    if (_openingDuePractice) return;

    final navigator = navigation.currentState;
    if (navigator == null) {
      // Defer until the main navigator is mounted.
      openRevision = true;
      return;
    }

    _openingDuePractice = true;
    navigator
        .push(
          MaterialPageRoute(builder: (_) => const PracticePage(dueOnly: true)),
        )
        .whenComplete(() => _openingDuePractice = false);
  }

  // --- Build ---

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Notebook>(
      future: startup,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          final notebook = snapshot.data!;
          if (openRevision) {
            openRevision = false;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _openDuePractice(notebook),
            );
          }
          return ChangeNotifierProvider.value(
            value: notebook,
            child: const AskAgain(),
          );
        }

        return MaterialApp(
          title: 'AskAgain',
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          home: SplashPage(
            error: snapshot.hasError ? snapshot.error.toString() : null,
            onRetry: () => setState(() => startup = openNotebook()),
          ),
        );
      },
    );
  }
}

/// Root widget for the running AskAgain application once startup completes.
class AskAgain extends StatelessWidget {
  const AskAgain({super.key});

  /// Chooses the initial screen based on authentication and onboarding state.
  Widget _resolveHomeScreen(Notebook notebook) {
    if (!notebook.active) return const AuthPage();
    if (!notebook.profileComplete) return const ProfileSetupPage();
    if (!notebook.tutorialComplete) return const TutorialPage();
    return const HomePage();
  }

  @override
  Widget build(BuildContext context) {
    final notebook = context.watch<Notebook>();

    return MaterialApp(
      title: 'AskAgain',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigation,
      theme: appTheme(
        Brightness.light,
        fontFamily: notebook.fontFamily,
        colorFriendly: notebook.colorFriendlyPalette,
      ),
      darkTheme: appTheme(
        Brightness.dark,
        fontFamily: notebook.fontFamily,
        colorFriendly: notebook.colorFriendlyPalette,
      ),
      themeMode: notebook.theme,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: StudyTextScaler(media.textScaler, notebook.textScale),
          ),
          child: child!,
        );
      },
      home: _resolveHomeScreen(notebook),
    );
  }
}
