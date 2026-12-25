import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/appearance.dart';
import '../data/notebook.dart';
import '../services/reminders.dart';
import 'about_page.dart';
import 'auth_page.dart';
import 'common.dart';
import 'tutorial_page.dart';

/// Displays learner profile details, appearance/accessibility preferences,
/// daily reminder settings, and account management actions.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  // --- Actions ---

  Future<void> _editProfileField(
    BuildContext context,
    Notebook book,
    StudyRecord profile,
    String key,
    String label,
  ) async {
    final updated = await input(context, label, profile[key] ?? '');
    if (updated == null) return;
    try {
      await book.save({...profile, key: updated});
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  Future<void> _updateExplanationDepth(
    BuildContext context,
    Notebook book,
    StudyRecord profile,
    String? depth,
  ) async {
    if (depth == null) return;
    try {
      await book.save({...profile, 'explanationDepth': depth});
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  Future<void> _toggleReminder(
    BuildContext context,
    Notebook book,
    StudyRecord profile,
    bool enabled,
  ) async {
    try {
      if (enabled && !await Reminders.permit()) {
        if (context.mounted) {
          context.message(
            'Allow notifications in Android settings to receive reminders.',
          );
        }
        return;
      }
      await book.save({...profile, 'remind': enabled});
      await Reminders.refresh(book);
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  Future<void> _toggleQuietHours(
    BuildContext context,
    Notebook book,
    StudyRecord profile,
    bool enabled,
  ) async {
    try {
      await book.save({...profile, 'quiet': enabled});
      await Reminders.refresh(book);
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  Future<void> _pickReminderTime(
    BuildContext context,
    Notebook book,
    StudyRecord profile,
    TimeOfDay initialTime,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (picked == null) return;
    try {
      await book.save({
        ...profile,
        'minutes': picked.hour * 60 + picked.minute,
      });
      await Reminders.refresh(book);
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  Future<void> _logout(BuildContext context, Notebook book) async {
    try {
      await Reminders.plugin.cancelAll();
      await book.logout();
      if (context.mounted) {
        Navigator.popUntil(context, (route) => route.isFirst);
      }
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  Future<void> _deleteAccount(BuildContext context, Notebook book) async {
    final confirmed = await confirm(
      context,
      book.guest ? 'Delete guest data?' : 'Delete your account?',
      'Your saved questions, notes, exams and progress will be permanently removed.',
    );
    if (!confirmed || !context.mounted) return;

    String? password;
    if (book.passwordAccount) {
      password = await passwordInput(context);
      if (password == null) return;
    }

    try {
      await Reminders.plugin.cancelAll();
      await book.deleteAccount(password);
      if (context.mounted) {
        Navigator.popUntil(context, (route) => route.isFirst);
      }
    } catch (error) {
      if (context.mounted) context.message(error);
    }
  }

  // --- UI Builders ---

  Widget _buildPalettePreviewCard(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const TitleLine('Colour Palette Preview'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _PaletteSwatch(
                  label: 'Study',
                  icon: Icons.menu_book_outlined,
                  fill: colorScheme.primaryContainer,
                  foreground: colorScheme.onPrimaryContainer,
                ),
                _PaletteSwatch(
                  label: 'Practice',
                  icon: Icons.edit_note,
                  fill: colorScheme.secondaryContainer,
                  foreground: colorScheme.onSecondaryContainer,
                ),
                _PaletteSwatch(
                  label: 'Progress',
                  icon: Icons.insights_outlined,
                  fill: colorScheme.tertiaryContainer,
                  foreground: colorScheme.onTertiaryContainer,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildAppearanceSection(BuildContext context, Notebook book) => [
    DropdownButtonFormField<ThemeMode>(
      key: ValueKey('theme-${book.theme.name}'),
      isExpanded: true,
      initialValue: book.theme,
      decoration: const InputDecoration(labelText: 'Appearance'),
      items: [
        for (final mode in ThemeMode.values)
          DropdownMenuItem(
            value: mode,
            child: Text(
              const {
                'system': 'Follow device',
                'dark': 'Dark',
                'light': 'Light',
              }[mode.name]!,
            ),
          ),
      ],
      onChanged: (mode) {
        if (mode != null) book.setTheme(mode);
      },
    ),
    SwitchListTile(
      title: const Text('Colour-friendly palette'),
      subtitle: const Text(
        'Turn this on if you are colour blind or find some colours hard to distinguish. It uses blue, orange and teal accents; off keeps the standard palette.',
      ),
      value: book.colorFriendlyPalette,
      onChanged: book.setColorFriendlyPalette,
    ),
    _buildPalettePreviewCard(context),
    DropdownButtonFormField<String>(
      key: ValueKey('font-${book.fontFamily}'),
      initialValue: book.fontFamily,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Font Type'),
      items: [
        for (final family in studyFontFamilies)
          DropdownMenuItem(
            value: family,
            child: Text(family, style: TextStyle(fontFamily: family)),
          ),
      ],
      onChanged: (family) {
        if (family != null) book.setFontFamily(family);
      },
    ),
    DropdownButtonFormField<String>(
      key: ValueKey('size-${book.textSize}'),
      initialValue: book.textSize,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Text Size',
        helperText:
            'Applies throughout AskAgain and respects your phone’s text size.',
      ),
      items: [
        for (final size in studyTextSizes.keys)
          DropdownMenuItem(value: size, child: Text(size)),
      ],
      onChanged: (size) {
        if (size != null) book.setTextSize(size);
      },
    ),
    const Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TitleLine('Reading Preview'),
            SizedBox(height: 8),
            Text('Ask again. Recall a little more each day.\nAa Bb Cc 123'),
          ],
        ),
      ),
    ),
  ];

  List<Widget> _buildReminderSection(
    BuildContext context,
    Notebook book,
    StudyRecord profile,
    TimeOfDay reminderTime,
  ) => [
    SwitchListTile(
      title: const Text('Daily Revision Reminder'),
      value: profile['remind'] == true,
      onChanged: (enabled) => _toggleReminder(context, book, profile, enabled),
    ),
    if (profile['remind'] == true) ...[
      SwitchListTile(
        title: const Text('Quiet Hours'),
        subtitle: const Text('Move reminders between 10 pm and 7 am to 7 am.'),
        value: profile['quiet'] == true,
        onChanged: (enabled) =>
            _toggleQuietHours(context, book, profile, enabled),
      ),
      ListTile(
        title: const Text('Reminder Time'),
        subtitle: Text(reminderTime.format(context)),
        onTap: () => _pickReminderTime(context, book, profile, reminderTime),
      ),
    ],
  ];

  List<Widget> _buildAccountActions(BuildContext context, Notebook book) => [
    TextButton.icon(
      onPressed: () => context.open(const TutorialPage(replay: true)),
      icon: const Icon(Icons.help_outline),
      label: const Text('Replay Tutorial'),
    ),
    TextButton.icon(
      onPressed: () => context.open(const AboutPage()),
      icon: const Icon(Icons.info_outline),
      label: const Text('About AskAgain'),
    ),
    if (book.guest)
      FilledButton(
        onPressed: () => context.open(const AuthPage(upgrade: true)),
        child: const Text('Sign in / Create account'),
      ),
    if (!book.guest)
      TextButton(
        onPressed: () => _logout(context, book),
        child: const Text('Log out'),
      ),
    TextButton.icon(
      icon: Icon(
        Icons.delete_outline,
        color: Theme.of(context).colorScheme.error,
      ),
      label: Text(
        book.guest ? 'Delete guest data' : 'Delete account',
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      onPressed: () => _deleteAccount(context, book),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Notebook>();
    final profile = book.profile;
    final reminderMinutes = profile['minutes'] as int? ?? 1080;
    final reminderTime = TimeOfDay(
      hour: reminderMinutes ~/ 60,
      minute: reminderMinutes % 60,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Profile and Settings')),
      body: PageBody([
        TitleLine(profile['name'] ?? 'Learner'),
        Text(
          book.guest
              ? 'Guest account • one PDF trial'
              : 'University study account',
        ),
        ListTile(
          title: const Text('Name'),
          subtitle: Text(profile['name'] ?? ''),
          trailing: const Icon(Icons.edit_outlined),
          onTap: () =>
              _editProfileField(context, book, profile, 'name', 'Name'),
        ),
        DropdownButtonFormField<String>(
          key: ValueKey('depth-${profileExplanationDepth(profile)}'),
          isExpanded: true,
          initialValue: profileExplanationDepth(profile),
          decoration: const InputDecoration(
            labelText: 'Preferred Explanation Depth',
          ),
          items: [
            for (final depth in explanationDepths)
              DropdownMenuItem(value: depth, child: Text(depth)),
          ],
          onChanged: (depth) =>
              _updateExplanationDepth(context, book, profile, depth),
        ),
        ..._buildAppearanceSection(context, book),
        ..._buildReminderSection(context, book, profile, reminderTime),
        ..._buildAccountActions(context, book),
      ]),
    );
  }
}

class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({
    required this.label,
    required this.icon,
    required this.fill,
    required this.foreground,
  });

  final String label;
  final IconData icon;
  final Color fill;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: foreground),
        const SizedBox(width: 7),
        Text(
          label,
          style: TextStyle(color: foreground, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

/// Prompts the user to re-enter their current password before sensitive
/// account operations such as permanent deletion.
Future<String?> passwordInput(BuildContext context) => showDialog<String>(
  context: context,
  builder: (_) => const _PasswordConfirmDialog(),
);

class _PasswordConfirmDialog extends StatefulWidget {
  const _PasswordConfirmDialog();

  @override
  State<_PasswordConfirmDialog> createState() => _PasswordConfirmDialogState();
}

class _PasswordConfirmDialogState extends State<_PasswordConfirmDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.isEmpty) {
      setState(() => _error = 'Enter your current password.');
      return;
    }
    Navigator.pop(context, _controller.text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Confirm Your Password'),
    content: TextField(
      controller: _controller,
      obscureText: true,
      decoration: InputDecoration(
        labelText: 'Current password',
        errorText: _error,
      ),
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Confirm')),
    ],
  );
}
