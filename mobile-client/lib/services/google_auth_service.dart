import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'firestore_service.dart';

/// Result of a successful Google sign-in / sign-up flow.
class GoogleAuthResult {
  const GoogleAuthResult({
    required this.displayName,
    required this.isNewAccount,
    required this.hasChildProfile,
  });

  final String displayName;
  final bool isNewAccount;
  final bool hasChildProfile;
}

/// Handles Google authentication via Firebase Auth across Web and Mobile.
class GoogleAuthService {
  GoogleAuthService._();

  static final GoogleAuthService instance = GoogleAuthService._();

  /// Signs the user in with Google and ensures a matching Firestore account exists.
  ///
  /// Returns `null` when the user cancels the Google account picker/popup.
  Future<GoogleAuthResult?> signInWithGoogle() async {
    final provider = GoogleAuthProvider()
      ..addScope('email')
      ..addScope('profile')
      ..setCustomParameters({'prompt': 'select_account'});

    try {
      final UserCredential credential;
      if (kIsWeb) {
        credential = await FirebaseAuth.instance.signInWithPopup(provider);
      } else {
        credential = await FirebaseAuth.instance.signInWithProvider(provider);
      }

      final user = credential.user;
      if (user == null) {
        return null;
      }

      final email = (user.email ?? '').trim();
      final fallbackName = email.contains('@')
          ? email.split('@').first
          : 'مستخدمة مَهد';
      final displayName = (user.displayName ?? '').trim().isNotEmpty
          ? user.displayName!.trim()
          : fallbackName;

      final accountState =
          await FirestoreService.instance.ensureGoogleAccountExists(
        displayName: displayName,
        email: email,
      );

      return GoogleAuthResult(
        displayName: displayName,
        isNewAccount: accountState.isNewAccount,
        hasChildProfile: accountState.hasChildProfile,
      );
    } on FirebaseAuthException catch (e) {
      // Treat user dismissal as a quiet cancellation rather than an error.
      if (e.code == 'popup-closed-by-user' ||
          e.code == 'cancelled-popup-request' ||
          e.code == 'web-context-canceled' ||
          e.code == 'canceled') {
        return null;
      }
      rethrow;
    }
  }
}
