import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Handles Google Sign-In credential retrieval and user reauthentication.
class AccountAuth {
  static const _configChannel = MethodChannel('askagain/config');

  /// Memoizes one-time Google Sign-In initialization; cleared on failure so
  /// subsequent attempts can retry.
  static Future<void>? _googleReady;

  /// Prompts the user to authenticate with Google and returns a Firebase
  /// [AuthCredential] backed by the returned ID token.
  static Future<AuthCredential> googleCredential() async {
    final clientId = await _configChannel.invokeMethod<String>(
      'googleClientId',
    );
    if (clientId == null || clientId.isEmpty) {
      throw StateError(
        'Enable Google sign-in in Firebase and download the updated google-services.json.',
      );
    }

    try {
      await (_googleReady ??= GoogleSignIn.instance.initialize(
        serverClientId: clientId,
      ));
    } catch (_) {
      _googleReady = null;
      rethrow;
    }

    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw StateError(
        'Google did not return a sign-in token. Please try again.',
      );
    }

    return GoogleAuthProvider.credential(idToken: idToken);
  }

  /// Reauthenticates the current Firebase user using their linked email/password
  /// or Google provider before sensitive account operations.
  static Future<void> reauthenticate(String? password) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('Sign in again before continuing.');
    }
    if (user.isAnonymous) return;

    final hasPassword = user.providerData.any(
      (provider) => provider.providerId == 'password',
    );
    final hasGoogle = user.providerData.any(
      (provider) => provider.providerId == 'google.com',
    );

    if (hasPassword && password != null && password.isNotEmpty) {
      await _reauthenticateWithPassword(user, password);
    } else if (hasGoogle) {
      await user.reauthenticateWithCredential(await googleCredential());
    } else {
      if (password == null || password.isEmpty) {
        throw StateError('Enter your current password.');
      }
      await _reauthenticateWithPassword(user, password);
    }
  }

  static Future<void> _reauthenticateWithPassword(
    User user,
    String password,
  ) async {
    final email = user.email;
    if (email == null || email.isEmpty) {
      throw StateError('No email address is linked to this account.');
    }
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
  }
}
