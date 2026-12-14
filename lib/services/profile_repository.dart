import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier, debugPrint;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';


/// The name and photo of the user.
class ProfileData {
  final String name;
  final Uint8List? photo; // null = no photo chosen yet

  const ProfileData({required this.name, this.photo});

  /// "Alex Carter" -> "Alex C." (used on Community posts).
  String get shortName {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return parts.first;
    return '${parts.first} ${parts.last[0].toUpperCase()}.';
  }

  /// First letter, shown when there is no photo.
  String get initial =>
      name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
}

/// Saves the profile name and photo on this phone (shared_preferences).
/// Listen to [profile] to refresh any screen that shows them.
class ProfileRepository {
  ProfileRepository._();
  static final ProfileRepository instance = ProfileRepository._();

  static const defaultName = 'Alex Carter';
  String get _accountSuffix => FirebaseAuth.instance.currentUser?.uid ?? 'local';
  String get _nameKey => 'profile_name_v1_$_accountSuffix';
  String get _photoKey => 'profile_photo_v1_$_accountSuffix';

  final ValueNotifier<ProfileData> profile = ValueNotifier<ProfileData>(
    const ProfileData(name: defaultName),
  );

  /// Call once when the app starts.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final name = prefs.getString(_nameKey);
      final photo64 = prefs.getString(_photoKey);
      profile.value = ProfileData(
        name: (name == null || name.trim().isEmpty)
            ? defaultName
            : name,
        photo: photo64 == null ? null : base64Decode(photo64),
      );
    } catch (e) {
      debugPrint('Could not load the profile: $e');
    }
  }

  Future<void> save({required String name, Uint8List? photo}) async {
    final prefs = await SharedPreferences.getInstance();
    final clean = name.trim();
    await prefs.setString(_nameKey, clean);
    if (photo == null) {
      await prefs.remove(_photoKey);
    } else {
      await prefs.setString(_photoKey, base64Encode(photo));
    }
    profile.value = ProfileData(name: clean, photo: photo);
  }

  void setNameFromCloud(String name) {
    final current = profile.value;
    if (current.name == name) return;
    profile.value = ProfileData(name: name, photo: current.photo);
  }

}
