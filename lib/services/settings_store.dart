import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'messaging_repository.dart';
import 'profile_repository.dart';
import 'shared_price_repository.dart';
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
  bool sharePurchaseHistory = false;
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
    final nameChangedAt = DateTime.now().millisecondsSinceEpoch;
    final prefs = await _p;
    await prefs.setInt('settings_name_updated_at_${_uid ?? FirebaseAuth.instance.currentUser?.uid ?? 'local'}', nameChangedAt);
    await _writeProfile({
      'name': v,
      'nameUpdatedAtMillis': nameChangedAt,
    });
    try {
      await FirebaseAuth.instance.currentUser?.updateDisplayName(v);
    } catch (error, stackTrace) {
      _reportSyncError(error, stackTrace);
    }
    await _publishDisplayName(v);
    name = v;
    ProfileRepository.instance.setNameFromCloud(v);
    await _persist('settings_name', v);
    notifyListeners();
  }

  Future<void> setEmail(String v) async {
    email = v;
    notifyListeners();
    await _persist('settings_email', v);
    await _writeProfile({'email': v});
  }

  Future<void> setDefaultMall(String v) async {
    defaultMall = v;
    notifyListeners();
    await _persist('settings_mall', v);
    await _writeProfile({'defaultMall': v});
  }

  Future<void> setSharePurchaseHistory(bool enabled) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Sign in to change price sharing.');
    final profile = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid);

    if (enabled) {
      await profile.set({
        'sharePurchaseHistory': true,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      final prefs = await _p;
      await prefs.setBool('share_purchase_history_${user.uid}', true);
      sharePurchaseHistory = true;
      notifyListeners();
      await SharedPriceRepository.instance.configure(
        uid: user.uid,
        enabled: true,
      );
    } else {
      await SharedPriceRepository.instance.configure(
        uid: user.uid,
        enabled: false,
      );
      await profile.set({
        'sharePurchaseHistory': false,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      final prefs = await _p;
      await prefs.setBool('share_purchase_history_${user.uid}', false);
      sharePurchaseHistory = false;
      notifyListeners();
    }
  }

  Future<void> _bindUser(User? user) async {
    final generation = ++_authGeneration;
    await _profileSubscription?.cancel();
    if (generation != _authGeneration) return;
    _profileSubscription = null;
    _uid = user?.uid;
    await ProfileRepository.instance.load();
    if (generation != _authGeneration) return;
    await UserDataSync.instance.bindUser(user);
    SharedPriceRepository.instance.bindUser(user?.uid);
    if (generation != _authGeneration) return;

    if (user == null) {
      final p = await _p;
      name =
          p.getString('settings_name') ??
          ProfileRepository.instance.profile.value.name;
      email = p.getString('settings_email') ?? 'alex@pricesphere.com';
      defaultMall = p.getString('settings_mall') ?? 'Walmart';
      sharePurchaseHistory = false;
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
    sharePurchaseHistory =
        p.getBool('share_purchase_history_${user.uid}') ?? false;
    if (sharePurchaseHistory) {
      _configureSharedPrices(user.uid, enabled: true);
    }
    await _publishDisplayName(name);
    notifyListeners();

    final profile = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid);
    _profileSubscription = profile.snapshots().listen((snapshot) {
      if (_uid != user.uid) return;
      if (!snapshot.exists) {
        unawaited(_writeProfile({
          'name': name,
          'email': email,
          'defaultMall': defaultMall,
          'sharePurchaseHistory': sharePurchaseHistory,
          'createdAt': FieldValue.serverTimestamp(),
        }));
        _configureSharedPrices(user.uid, enabled: sharePurchaseHistory);
        unawaited(_publishDisplayName(name));
        return;
      }

      final data = snapshot.data()!;
      final cloudName = _stringOr(data['name'], user.displayName ?? name);
      final localName = _savedValue(p, 'settings_name', user.uid);
      final localNameChangedAt =
          p.getInt('settings_name_updated_at_${user.uid}');
      final cloudNameChangedAt =
          (data['nameUpdatedAtMillis'] as num?)?.toInt() ?? 0;
      final localNameIsNewer = localName != null &&
          localName != cloudName &&
          (localNameChangedAt == null ||
              localNameChangedAt > cloudNameChangedAt);
      if (localNameIsNewer) {
        name = localName;
        final changedAt = localNameChangedAt ??
            DateTime.now().millisecondsSinceEpoch;
        unawaited(
          p.setInt('settings_name_updated_at_${user.uid}', changedAt),
        );
        unawaited(
          _writeProfile({
            'name': localName,
            'nameUpdatedAtMillis': changedAt,
          }),
        );
        unawaited(user.updateDisplayName(localName));
      } else {
        name = cloudName;
        unawaited(_persist('settings_name', name));
        unawaited(
          p.setInt(
            'settings_name_updated_at_${user.uid}',
            cloudNameChangedAt == 0
                ? DateTime.now().millisecondsSinceEpoch
                : cloudNameChangedAt,
          ),
        );
      }
      email = _stringOr(data['email'], user.email ?? email);
      defaultMall = _stringOr(data['defaultMall'], defaultMall);
      sharePurchaseHistory = data['sharePurchaseHistory'] == true;
      ProfileRepository.instance.setNameFromCloud(name);
      syncError = null;
      notifyListeners();
      unawaited(
        p.setBool('share_purchase_history_${user.uid}', sharePurchaseHistory),
      );
      _configureSharedPrices(user.uid, enabled: sharePurchaseHistory);
      unawaited(_publishDisplayName(name));
      unawaited(
        _persistAll().catchError((Object error, StackTrace stackTrace) {
          _reportSyncError(error, stackTrace);
        }),
      );
    }, onError: _reportSyncError);
  }

  String? _savedValue(SharedPreferences prefs, String key, String uid) =>
      prefs.getString('${key}_$uid');

  void _configureSharedPrices(String uid, {required bool enabled}) {
    unawaited(
      SharedPriceRepository.instance
          .configure(uid: uid, enabled: enabled)
          .catchError((Object error, StackTrace stackTrace) {
            _reportSyncError(error, stackTrace);
          }),
    );
  }

  Future<void> _publishDisplayName(String value) async {
    try {
      await MessagingRepository.instance.upsertPublicProfile(value);
    } catch (error, stackTrace) {
      _reportSyncError(error, stackTrace);
    }
  }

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

  Future<void> _writeProfile(Map<String, Object?> values) async {
    final uid = _uid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .set({
            ...values,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
      if (_uid == uid) {
        syncError = null;
        notifyListeners();
      }
    } catch (error, stackTrace) {
      _reportSyncError(error, stackTrace);
    }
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
