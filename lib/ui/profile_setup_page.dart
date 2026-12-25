import 'package:material_ui/material_ui.dart';

import '../data/notebook.dart';
import 'common.dart';

/// Onboarding screen shown after sign-up to collect the learner's display name
/// and preferred explanation depth.
class ProfileSetupPage extends StatefulWidget {
  const ProfileSetupPage({super.key});

  @override
  State<ProfileSetupPage> createState() => _ProfileSetupPageState();
}

class _ProfileSetupPageState extends State<ProfileSetupPage> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(
    text: context.book.profile['name'] ?? '',
  );
  late String _explanationDepth = profileExplanationDepth(context.book.profile);
  bool _saving = false;
  String _error = '';

  // --- Lifecycle ---

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  // --- Actions ---

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await context.book.finishProfile(
        _nameController.text.trim(),
        _explanationDepth,
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // --- UI ---

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Set up Your Profile')),
    body: Form(
      key: _formKey,
      child: PageBody([
        const TitleLine('How Should We Address You?'),
        TextFormField(
          controller: _nameController,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Display Name',
            helperText: 'You can use your first name or a nickname.',
          ),
          validator: (value) =>
              (value ?? '').trim().isEmpty ? 'Enter your display name' : null,
        ),
        DropdownButtonFormField<String>(
          initialValue: _explanationDepth,
          decoration: const InputDecoration(
            labelText: 'Preferred Explanation Depth',
          ),
          items: [
            for (final depth in explanationDepths)
              DropdownMenuItem(value: depth, child: Text(depth)),
          ],
          onChanged: (value) => _explanationDepth = value!,
        ),
        if (_error.isNotEmpty)
          Text(
            _error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving…' : 'Start learning'),
        ),
      ]),
    ),
  );
}
