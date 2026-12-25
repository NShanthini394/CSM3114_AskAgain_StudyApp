import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/heading_case.dart';
import '../data/notebook.dart';

// --- Constants ---

/// Ordered self-assessment rating labels used across practice and progress views.
const ratings = ['Forgot', 'Partially remembered', 'Understood', 'Mastered'];

// --- Context Extensions ---

/// Convenience helpers on [BuildContext] for notebook access, navigation, and snackbars.
extension StudyContext on BuildContext {
  Notebook get book => read<Notebook>();

  Future<T?> open<T>(Widget page) =>
      Navigator.of(this).push<T>(MaterialPageRoute(builder: (_) => page));

  void message(Object text) =>
      ScaffoldMessenger.of(this)
          .showSnackBar(SnackBar(content: Text(text.toString())));
}

// --- Dialog Helpers ---

/// Prompts the user for a non-empty text value (up to 100 characters).
Future<String?> input(
  BuildContext context,
  String title, [
  String initial = '',
]) async {
  var currentValue = initial;
  String? errorText;

  return showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) {
        void submit() {
          if (currentValue.trim().isEmpty) {
            setDialogState(() => errorText = 'Enter a name first.');
            return;
          }
          Navigator.pop(dialogContext, currentValue.trim());
        }

        return AlertDialog(
          title: Text(headingCase(title)),
          content: TextFormField(
            initialValue: initial,
            autofocus: true,
            maxLength: 100,
            decoration: InputDecoration(errorText: errorText),
            onChanged: (text) {
              currentValue = text;
              if (errorText != null) setDialogState(() => errorText = null);
            },
            onFieldSubmitted: (_) => submit(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('Save')),
          ],
        );
      },
    ),
  );
}

/// Shows a confirmation dialog and returns true if the user taps "Continue".
Future<bool> confirm(BuildContext context, String title, String details) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(headingCase(title)),
      content: Text(details),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
  return result ?? false;
}

// --- Shared Layout Widgets ---

/// Standard responsive scrolling body with consistent horizontal constraints and spacing.
class PageBody extends StatelessWidget {
  const PageBody(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 96),
            children: [
              for (final child in children)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: child,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bold section heading styled with the current theme's `titleLarge`.
class TitleLine extends StatelessWidget {
  const TitleLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}
