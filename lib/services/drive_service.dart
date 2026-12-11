import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// A short message that is safe to show to the user.
class DriveException implements Exception {
  DriveException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Connects the user's Google Drive and saves receipt photos in a
/// "PriceSphere Receipts" folder. The app only sees files it created itself
/// (the drive.file scope), never the rest of the user's Drive.
class DriveService {
  DriveService._();
  static final DriveService instance = DriveService._();

  // Keep this aligned with the OAuth web client registered in Firebase.
  static const String _serverClientId =
      '267232476171-33qk7hsip9va42pdrhk295ju5dkkrghk.apps.googleusercontent.com';
  static const _scopes = <String>[drive.DriveApi.driveFileScope];
  static const _folderName = 'PriceSphere Receipts';
  static const _connectedKey = 'drive_connected';
  static const _folderKey = 'drive_folder_id';

  /// The connected Google account's email, or null when not connected.
  final ValueNotifier<String?> email = ValueNotifier<String?>(null);

  GoogleSignInAccount? _account;
  Future<void>? _init;

  bool get isConnected => _account != null;

  Future<void> _ensureInitialized() async {
    try {
      await (_init ??= defaultTargetPlatform == TargetPlatform.android
          ? GoogleSignIn.instance.initialize()
          : GoogleSignIn.instance.initialize(serverClientId: _serverClientId));
    } catch (_) {
      _init = null; // try again next time
      rethrow;
    }
  }

  /// Silently reconnects if the user connected Drive before.
  Future<void> restore() async {
    if (kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_connectedKey) != true) return;

      await _ensureInitialized();
      final account = await GoogleSignIn.instance
          .attemptLightweightAuthentication();
      if (account == null) return;

      final auth = await account.authorizationClient.authorizationForScopes(
        _scopes,
      );
      if (auth == null) return; // the user removed the permission

      _account = account;
      email.value = account.email;
    } catch (e) {
      debugPrint('Drive restore failed: $e');
    }
  }

  /// Asks the user to sign in and allow access. Throws [DriveException].
  Future<void> connect() async {
    if (kIsWeb) {
      throw DriveException('Google Drive works in the Android app.');
    }
    try {
      await _ensureInitialized();
      final account = await GoogleSignIn.instance.authenticate(
        scopeHint: _scopes,
      );
      var auth = await account.authorizationClient.authorizationForScopes(
        _scopes,
      );
      auth ??= await account.authorizationClient.authorizeScopes(_scopes);

      _account = account;
      email.value = account.email;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_connectedKey, true);
    } on GoogleSignInException catch (e) {
      if (e.code.name == 'canceled') {
        throw DriveException('Connection cancelled.');
      }
      throw DriveException(
        'Could not connect to Google Drive (${e.code.name}). '
        'Check the Google Cloud setup.',
      );
    }
  }

  Future<void> disconnect() async {
    try {
      await GoogleSignIn.instance.disconnect();
    } catch (e) {
      debugPrint('Drive disconnect: $e');
    }
    _account = null;
    email.value = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_connectedKey);
    await prefs.remove(_folderKey);
  }

  /// Uploads a receipt photo and returns its Drive file id,
  /// or null when Drive is not connected.
  Future<String?> uploadReceipt(
    Uint8List bytes,
    String fileName, {
    String mimeType = 'image/jpeg',
  }) async {
    final account = _account;
    if (account == null) return null;

    final client = _AuthClient(await _authHeaders(account));
    try {
      final api = drive.DriveApi(client);
      final folderId = await _ensureFolder(api);
      final created = await api.files.create(
        drive.File(name: fileName, parents: [folderId]),
        uploadMedia: drive.Media(
          Stream<List<int>>.value(bytes),
          bytes.length,
          contentType: mimeType,
        ),
        $fields: 'id',
      );
      return created.id;
    } finally {
      client.close();
    }
  }

  Future<Map<String, String>> _authHeaders(GoogleSignInAccount account) async {
    final client = account.authorizationClient;
    var headers = await client.authorizationHeaders(_scopes);
    if (headers == null) {
      await client.authorizeScopes(_scopes);
      headers = await client.authorizationHeaders(_scopes);
    }
    if (headers == null) {
      throw DriveException('Google did not allow access to Drive.');
    }
    return headers;
  }

  Future<String> _ensureFolder(drive.DriveApi api) async {
    final prefs = await SharedPreferences.getInstance();

    final cached = prefs.getString(_folderKey);
    if (cached != null) {
      try {
        final f =
            await api.files.get(cached, $fields: 'id,trashed') as drive.File;
        if (f.trashed != true) return cached;
      } catch (_) {
        // The folder was deleted; make a new one below.
      }
    }

    final found = await api.files.list(
      q:
          "mimeType='application/vnd.google-apps.folder' "
          "and name='$_folderName' and trashed=false",
      spaces: 'drive',
      $fields: 'files(id)',
    );
    final existing = found.files;
    var id = (existing != null && existing.isNotEmpty)
        ? existing.first.id
        : null;

    id ??= (await api.files.create(
      drive.File(
        name: _folderName,
        mimeType: 'application/vnd.google-apps.folder',
      ),
      $fields: 'id',
    )).id;

    if (id == null) throw DriveException('Could not create the Drive folder.');
    await prefs.setString(_folderKey, id);
    return id;
  }
}

/// Adds the Google sign-in headers to every request.
class _AuthClient extends http.BaseClient {
  _AuthClient(this._headers);

  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }
}
