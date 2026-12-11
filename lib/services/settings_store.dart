import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'profile_repository.dart';
import 'user_data_sync.dart';

/// User settings cached locally and synchronized with users/{uid}.
class SettingsStore extends ChangeNotifier {
  SettingsStore._();
  static final SettingsStore instance = SettingsStore._();

  SharedPreferences? _prefs;
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _profileSubscription;
  String? _uid;
  bool _loaded = false;
  int _authGeneration = 0;

  String name = 'Alex Carter';
  String email = 'alex@pricesphere.com';
  String defaultMall = 'Walmart';
  String? syncError;

  Future<SharedPreferences> get _p async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<void> load() async {
    if (_loaded) return;
    final p = await _p;
    name =
        p.getString('settings_name') ??
        ProfileRepository.instance.profile.value.name;
    email = p.getString('settings_email') ?? email;
    defaultMall = p.getString('settings_mall') ?? defaultMall;
    _loaded = true;
    notifyListeners();

    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
      _bindUser,
      onError: _reportSyncError,
    );
    await _bindUser(FirebaseAuth.instance.currentUser);
  }

  Future<void> setName(String v) async {
    name = v;
    ProfileRepository.instance.setNameFromCloud(v);
    notifyListeners();
    await _persist('settings_name', v);
    _writeProfile({'name': v});
  }

  Future<void> setEmail(String v) async {
    email = v;
    notifyListeners();
    await _persist('settings_email', v);
    _writeProfile({'email': v});
  }

  Future<void> setDefaultMall(String v) async {
    defaultMall = v;
    notifyListeners();
    await _persist('settings_mall', v);
    _writeProfile({'defaultMall': v});
  }

  Future<void> _bindUser(User? user) async {
    final generation = ++_authGeneration;
    await _profileSubscription?.cancel();
    if (generation != _authGeneration) return;
    _profileSubscription = null;
    _uid = user?.uid;
    await UserDataSync.instance.bindUser(user);
    if (generation != _authGeneration) return;

    if (user == null) {
      final p = await _p;
      name =
          p.getString('settings_name') ??
          ProfileRepository.instance.profile.value.name;
      email = p.getString('settings_email') ?? 'alex@pricesphere.com';
      defaultMall = p.getString('settings_mall') ?? 'Walmart';
      syncError = null;
      notifyListeners();
      return;
    }

    final p = await _p;
    name =
        _savedValue(p, 'settings_name', user.uid) ??
        user.displayName ??
        'Alex Carter';
    email = user.email ?? '';
    defaultMall = _savedValue(p, 'settings_mall', user.uid) ?? 'Walmart';
    notifyListeners();

    final profile = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid);
    _profileSubscription = profile.snapshots().listen((snapshot) {
      if (_uid != user.uid) return;
      if (!snapshot.exists) {
        _writeProfile({
          'name': name,
          'email': email,
          'defaultMall': defaultMall,
          'createdAt': FieldValue.serverTimestamp(),
        });
        return;
      }

      final data = snapshot.data()!;
      name = _stringOr(data['name'], user.displayName ?? name);
      email = _stringOr(data['email'], user.email ?? email);
      defaultMall = _stringOr(data['defaultMall'], defaultMall);
      ProfileRepository.instance.setNameFromCloud(name);
      syncError = null;
      notifyListeners();
      unawaited(
        _persistAll().catchError((Object error, StackTrace stackTrace) {
          _reportSyncError(error, stackTrace);
        }),
      );
    }, onError: _reportSyncError);
  }

  String? _savedValue(SharedPreferences prefs, String key, String uid) =>
      prefs.getString('${key}_$uid');

  String _stringOr(Object? value, String fallback) =>
      value is String && value.trim().isNotEmpty ? value : fallback;

  Future<void> _persist(String key, String value) async {
    final p = await _p;
    final uid = _uid ?? FirebaseAuth.instance.currentUser?.uid;
    await p.setString(uid == null ? key : '${key}_$uid', value);
    if (uid == null) await p.setString(key, value);
  }

  Future<void> _persistAll() async {
    await Future.wait([
      _persist('settings_name', name),
      _persist('settings_email', email),
      _persist('settings_mall', defaultMall),
    ]);
  }

  void _writeProfile(Map<String, Object?> values) {
    final uid = _uid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    unawaited(
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .set({
            ...values,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true))
          .then<void>((_) {
            if (_uid == uid) {
              syncError = null;
              notifyListeners();
            }
          })
          .catchError((Object error, StackTrace stackTrace) {
            _reportSyncError(error, stackTrace);
          }),
    );
  }

  void _reportSyncError(Object error, [StackTrace? stackTrace]) {
    debugPrint('Profile sync failed: $error');
    syncError = error.toString();
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_authSubscription?.cancel());
    unawaited(_profileSubscription?.cancel());
    super.dispose();
  }
}
