import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

/// Stores compressed shared photos separately from Firestore documents.
class SharedMediaRepository {
  SharedMediaRepository._();
  static final SharedMediaRepository instance = SharedMediaRepository._();

  static const maxImageBytes = 400 * 1024;
  final Map<String, Future<Uint8List?>> _cache = {};

  DatabaseReference get _media => FirebaseDatabase.instance.ref('media');

  Future<String> uploadImage(Uint8List bytes) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to share an image.');
    if (bytes.isEmpty || bytes.lengthInBytes > maxImageBytes) {
      throw StateError('Choose an image smaller than 400 KB.');
    }

    late final DatabaseReference reference;
    late final String id;
    try {
      reference = _media.push();
      final key = reference.key;
      if (key == null) throw StateError('Could not create an image reference.');
      id = key;
      await reference.set({'ownerUid': uid, 'data': base64Encode(bytes)});
    } catch (error) {
      throw StateError(
        'Could not upload the image. Enable Firebase Realtime Database and configure its URL. ($error)',
      );
    }
    _cache[id] = Future.value(bytes);
    return id;
  }

  Future<void> deleteImage(String id) async {
    try {
      await _media.child(id).remove();
      _cache.remove(id);
    } catch (_) {
      // Cleanup is best-effort; the image may already be referenced remotely.
    }
  }

  Future<Uint8List?> loadImage(String id) => _cache.putIfAbsent(id, () async {
    try {
      final snapshot = await _media.child(id).get();
      final encoded = snapshot.child('data').value;
      if (encoded is! String) return null;
      return Uint8List.fromList(base64Decode(encoded));
    } catch (_) {
      return null;
    }
  });
}
