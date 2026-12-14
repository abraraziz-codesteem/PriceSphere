import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'messaging_repository.dart';
import 'community_repository.dart';
import 'shared_price_repository.dart';
import 'settings_store.dart';
import 'user_data_sync.dart';

class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  static const _googleServerClientId =
      '267232476171-33qk7hsip9va42pdrhk295ju5dkkrghk.apps.googleusercontent.com';

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  Future<void>? _googleInitialization;

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> createAccount({
    required String name,
    required String email,
    required String password,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await credential.user?.updateDisplayName(name.trim());
    await SettingsStore.instance.setName(name.trim());
  }

  Future<void> sendPasswordReset(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> signInWithGoogle() async {
    if (kIsWeb) {
      await _auth.setPersistence(Persistence.LOCAL);
      await _auth.signInWithPopup(GoogleAuthProvider());
      return;
    }
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      await _ensureGoogleInitialized();
      late final GoogleSignInAccount account;
      try {
        account = await _googleSignIn.authenticate();
      } on GoogleSignInException catch (error) {
        if (error.code == GoogleSignInExceptionCode.canceled) return;
        rethrow;
      }

      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw FirebaseAuthException(
          code: 'missing-google-id-token',
          message:
              'Google sign-in did not return an ID token. Check the OAuth '
              'client configuration.',
        );
      }
      await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
      return;
    }
    throw FirebaseAuthException(
      code: 'operation-not-supported-in-this-environment',
      message: 'Google sign-in is not supported on this platform.',
    );
  }

  Future<void> signOut() async {
    await _auth.signOut();
    if (!_supportsNativeGoogleSignIn) return;
    await _ensureGoogleInitialized();
    await _googleSignIn.signOut();
  }

  bool get _supportsNativeGoogleSignIn =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  bool get requiresPasswordReauthentication =>
      currentUser?.providerData.any(
        (provider) => provider.providerId == 'password',
      ) ??
      false;

  Future<void> deleteAccount({String? password}) async {
    final user = currentUser;
    if (user == null) return;

    final providers = user.providerData.map((item) => item.providerId);
    if (providers.contains('password')) {
      if (password == null || user.email == null) {
        throw FirebaseAuthException(
          code: 'requires-password-confirmation',
          message: 'Enter your password to confirm account deletion.',
        );
      }
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: user.email!, password: password),
      );
    } else if (providers.contains('google.com')) {
      if (_supportsNativeGoogleSignIn) {
        await user.reauthenticateWithCredential(
          await _googleCredentialFromAccountChooser(),
        );
      } else {
        await user.reauthenticateWithProvider(GoogleAuthProvider());
      }
    } else {
      throw FirebaseAuthException(
        code: 'operation-not-supported-in-this-environment',
        message: 'This account cannot be reauthenticated for deletion.',
      );
    }

    await SharedPriceRepository.instance.configure(
      uid: user.uid,
      enabled: false,
    );
    await SharedPriceRepository.instance.deleteOwnedPrices(user.uid);
    await CommunityRepository.instance.deleteAuthoredPublicPosts(user.uid);
    await CommunityRepository.instance.deletePublicFollows(user.uid);
    await MessagingRepository.instance.deleteAccountData(user.uid);
    await UserDataSync.instance.deleteAccountData(user.uid);
    await user.delete();
    if (_supportsNativeGoogleSignIn) {
      await _ensureGoogleInitialized();
      await _googleSignIn.signOut();
    }
  }

  Future<void> _ensureGoogleInitialized() async {
    _googleInitialization ??= defaultTargetPlatform == TargetPlatform.android
        ? _googleSignIn.initialize()
        : _googleSignIn.initialize(serverClientId: _googleServerClientId);
    try {
      await _googleInitialization;
    } catch (_) {
      _googleInitialization = null;
      rethrow;
    }
  }

  Future<AuthCredential> _googleCredentialFromAccountChooser() async {
    await _ensureGoogleInitialized();
    final account = await _googleSignIn.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw FirebaseAuthException(
        code: 'missing-google-id-token',
        message:
            'Google sign-in did not return an ID token. Check the OAuth '
            'client configuration.',
      );
    }
    return GoogleAuthProvider.credential(idToken: idToken);
  }

  static String messageFor(Object error) {
    if (error is! FirebaseAuthException) {
      return 'Could not complete the request: $error';
    }
    switch (error.code) {
      case 'invalid-email':
        return 'Enter a valid email address.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'The email or password is incorrect.';
      case 'email-already-in-use':
        return 'An account already exists for this email.';
      case 'weak-password':
        return 'Choose a password with at least 6 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait and try again.';
      case 'network-request-failed':
        return 'Could not connect. Check your internet connection.';
      case 'operation-not-allowed':
        return 'This sign-in method is not enabled for this app.';
      case 'operation-not-supported-in-this-environment':
        return error.message ?? 'This sign-in method is unavailable here.';
      case 'missing-google-id-token':
        return error.message ?? 'Google sign-in returned no ID token.';
      case 'requires-recent-login':
        return 'Please sign in again before deleting your account.';
      default:
        return 'Authentication failed (${error.code}): '
            '${error.message ?? 'Please try again.'}';
    }
  }
}
