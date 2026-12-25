import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'common.dart';

/// Maps Firebase and generic authentication errors to user-friendly messages.
String _authErrorMessage(Object error) {
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'invalid-credential' || 'wrong-password' || 'user-not-found' =>
        'Incorrect email or password. Check your details and try again.',
      'invalid-email' => 'Enter a valid email address.',
      'email-already-in-use' || 'credential-already-in-use' =>
        'An account with this email already exists. Try signing in instead.',
      'weak-password' =>
        'Choose a stronger password with at least 6 characters.',
      'too-many-requests' =>
        'Too many sign-in attempts. Please wait a moment and try again.',
      'network-request-failed' =>
        'No internet connection. Check your network and try again.',
      'user-disabled' => 'This account has been disabled.',
      'account-exists-with-different-credential' =>
        'This email is already linked to another sign-in method.',
      _ => error.message ?? 'Could not sign in right now. Please try again.',
    };
  }
  return error.toString().replaceFirst(
    RegExp(r'^(Bad state|Exception|StateError): '),
    '',
  );
}

/// Sign-in, registration, and guest-upgrade screen for AskAgain.
class AuthPage extends StatefulWidget {
  const AuthPage({super.key, this.upgrade = false});

  /// When true, upgrades the current anonymous guest session and pops on success.
  final bool upgrade;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  // --- Fields & Controllers ---

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isRegisterMode = false;
  bool _isBusy = false;
  bool _isPasswordVisible = false;
  String _errorMessage = '';

  // --- Lifecycle ---

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // --- Actions ---

  Future<void> _performAuthAction(Future<void> Function() action) async {
    setState(() {
      _isBusy = true;
      _errorMessage = '';
    });
    try {
      await action();
      if (widget.upgrade && mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _errorMessage = _authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _submitEmailForm() {
    if (!_formKey.currentState!.validate()) return;
    final book = context.book;
    _performAuthAction(
      () => book.login(
        _emailController.text.trim(),
        _passwordController.text,
        register: _isRegisterMode,
      ),
    );
  }

  // --- UI Builders ---

  List<Widget> _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    return [
      Icon(Icons.menu_book_rounded, size: 64, color: theme.colorScheme.primary),
      Text(
        _isRegisterMode ? 'Create Your Account' : 'Welcome to AskAgain',
        textAlign: TextAlign.center,
        style: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      Text(
        widget.upgrade
            ? 'Keep your questions and progress when you sign in.'
            : 'Turn your notes into questions and build your revision routine.',
        textAlign: TextAlign.center,
      ),
    ];
  }

  Widget _buildEmailField() {
    return TextFormField(
      controller: _emailController,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      decoration: const InputDecoration(labelText: 'Email'),
      validator: (value) =>
          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value?.trim() ?? '')
          ? 'Enter a valid email'
          : null,
    );
  }

  Widget _buildPasswordField() {
    return TextFormField(
      controller: _passwordController,
      obscureText: !_isPasswordVisible,
      autofillHints: [
        _isRegisterMode ? AutofillHints.newPassword : AutofillHints.password,
      ],
      decoration: InputDecoration(
        labelText: 'Password',
        suffixIcon: IconButton(
          tooltip: _isPasswordVisible ? 'Hide password' : 'Show password',
          onPressed: () =>
              setState(() => _isPasswordVisible = !_isPasswordVisible),
          icon: Icon(
            _isPasswordVisible ? Icons.visibility_off : Icons.visibility,
          ),
        ),
      ),
      validator: (value) =>
          (value ?? '').length < 6 ? 'Use at least six characters' : null,
    );
  }

  Widget _buildSubmitButton() {
    final label = _isBusy
        ? 'Please wait…'
        : _isRegisterMode
        ? 'Create account'
        : 'Sign in';

    return FilledButton(
      onPressed: _isBusy ? null : _submitEmailForm,
      child: Text(label),
    );
  }

  List<Widget> _buildGuestSection() {
    if (widget.upgrade) return const [];
    return [
      TextButton(
        onPressed: _isBusy
            ? null
            : () => _performAuthAction(context.book.startGuest),
        child: const Text('Try as guest'),
      ),
      const Text(
        'Guest trial includes one PDF question set. Sign in to generate more.',
        textAlign: TextAlign.center,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final book = context.book;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AskAgain'),
        actions: [
          TextButton(
            onPressed: _isBusy
                ? null
                : () => setState(() {
                    _isRegisterMode = !_isRegisterMode;
                    _errorMessage = '';
                  }),
            child: Text(_isRegisterMode ? 'Sign in' : 'Create account'),
          ),
        ],
      ),
      body: AutofillGroup(
        child: Form(
          key: _formKey,
          child: PageBody([
            ..._buildHeader(context),
            OutlinedButton.icon(
              onPressed: _isBusy
                  ? null
                  : () => _performAuthAction(book.googleLogin),
              icon: const Icon(Icons.account_circle_outlined),
              label: const Text('Continue with Google'),
            ),
            const Text('Or use your email', textAlign: TextAlign.center),
            _buildEmailField(),
            _buildPasswordField(),
            if (_errorMessage.isNotEmpty)
              Text(
                _errorMessage,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            _buildSubmitButton(),
            ..._buildGuestSection(),
          ]),
        ),
      ),
    );
  }
}
