import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'drive_service.dart';

class PublicProfile {
  const PublicProfile({required this.uid, required this.displayName});

  final String uid;
  final String displayName;
  factory PublicProfile.fromMap(String uid, Map<String, dynamic> data) =>
      PublicProfile(uid: uid, displayName: data['displayName'] as String);
}

class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.participants,
    required this.lastMessage,
    required this.updatedAt,
    this.unreadCounts = const {},
    this.hiddenFor = const [],
  });

  final String id;
  final List<String> participants;
  final String lastMessage;
  final DateTime updatedAt;
  final Map<String, int> unreadCounts;
  final List<String> hiddenFor;

  int unreadFor(String uid) => unreadCounts[uid] ?? 0;

  factory ChatConversation.fromMap(String id, Map<String, dynamic> data) =>
      ChatConversation(
        id: id,
        participants: List<String>.from(data['participants'] as List),
        lastMessage: data['lastMessage'] as String? ?? '',
        updatedAt: _dateTime(data['updatedAt']),
        unreadCounts: {
          for (final entry in (data['unreadCounts'] as Map? ?? {}).entries)
            entry.key as String: (entry.value as num).toInt(),
        },
        hiddenFor: List<String>.from(data['hiddenFor'] as List? ?? const []),
      );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderUid,
    required this.text,
    required this.createdAt,
    this.imageId,
    this.imageUrl,
  });

  final String id;
  final String senderUid;
  final String text;
  final DateTime createdAt;
  final String? imageId;
  final String? imageUrl;

  factory ChatMessage.fromMap(String id, Map<String, dynamic> data) =>
      ChatMessage(
        id: id,
        senderUid: data['senderUid'] as String,
        text: data['text'] as String,
        createdAt: _dateTime(data['createdAt']),
        imageId: data['imageId'] as String?,
        imageUrl: data['imageUrl'] as String?,
      );
}

DateTime _dateTime(Object? value) =>
    value is Timestamp ? value.toDate() : DateTime.now();

class MessagingRepository {
  MessagingRepository._();
  static final MessagingRepository instance = MessagingRepository._();

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _profiles =>
      _firestore.collection('public_profiles');
  CollectionReference<Map<String, dynamic>> get _conversations =>
      _firestore.collection('conversations');

  Future<void> upsertPublicProfile(String displayName) async {
    final user = FirebaseAuth.instance.currentUser;
    final cleanName = displayName.trim();
    if (user == null || cleanName.isEmpty) return;

    final data = <String, dynamic>{
      'displayName': cleanName,
      'nameLower': cleanName.toLowerCase(),
      'updatedAt': FieldValue.serverTimestamp(),
      // Also removes avatar data written by earlier app versions.
      'avatarBase64': FieldValue.delete(),
    };
    await _profiles.doc(user.uid).set(data, SetOptions(merge: true));
  }

  Future<List<PublicProfile>> searchPeople(String query) async {
    final user = FirebaseAuth.instance.currentUser;
    final normalized = query.trim().toLowerCase();
    if (user == null) throw StateError('Sign in to find people.');
    if (normalized.length < 2) return const [];

    final result = await _profiles
        .orderBy('nameLower')
        .startAt([normalized])
        .endAt(['$normalized\uf8ff'])
        .limit(25)
        .get();
    return [
      for (final doc in result.docs)
        if (doc.id != user.uid) PublicProfile.fromMap(doc.id, doc.data()),
    ];
  }

  Future<PublicProfile?> getProfile(String uid) async {
    final doc = await _profiles.doc(uid).get();
    final data = doc.data();
    return data == null ? null : PublicProfile.fromMap(doc.id, data);
  }

  Stream<List<ChatConversation>> watchConversations() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return Stream.error(StateError('Sign in to view messages.'));
    }

    return _conversations
        .where('participants', arrayContains: uid)
        .orderBy('updatedAt', descending: true)
        .limit(50)
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              if (!(doc.data()['hiddenFor'] as List? ?? const []).contains(uid))
                ChatConversation.fromMap(doc.id, doc.data()),
          ],
        );
  }

  Stream<List<ChatMessage>> watchMessages(String conversationId) =>
      _conversations
          .doc(conversationId)
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(100)
          .snapshots()
          .map(
            (snapshot) => [
              for (final doc in snapshot.docs)
                ChatMessage.fromMap(doc.id, doc.data()),
            ],
          );

  Future<String> getOrCreateConversation(String otherUid) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to message people.');
    if (uid == otherUid) throw ArgumentError('You cannot message yourself.');

    final participants = [uid, otherUid]..sort();
    final id = conversationIdFor(participants[0], participants[1]);
    final reference = _conversations.doc(id);
    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(reference);
      if (existing.exists) return;
      transaction.set(reference, {
        'participants': participants,
        'lastMessage': '',
        'lastMessageId': '',
        'lastMessageAt': FieldValue.serverTimestamp(),
        'lastSenderUid': '',
        'unreadCounts': {uid: 0, otherUid: 0},
        'hiddenFor': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
    return id;
  }

  Future<void> sendMessage(
    String conversationId,
    String text, {
    String? imageId,
    String? imageUrl,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to send messages.');
    final cleanText = text.trim();
    if ((cleanText.isEmpty && imageId == null) || cleanText.length > 2000) {
      throw ArgumentError('Add text or an image, up to 2000 characters.');
    }
    final messageText = cleanText.isEmpty ? 'Photo' : cleanText;

    final conversation = _conversations.doc(conversationId);
    final message = conversation.collection('messages').doc();
    await _firestore.runTransaction((transaction) async {
      final current = await transaction.get(conversation);
      if (!current.exists) throw StateError('Conversation no longer exists.');
      final participants = List<String>.from(
        current.data()?['participants'] as List? ?? const [],
      );
      if (!participants.contains(uid) || participants.length != 2) {
        throw StateError('You are not a participant in this conversation.');
      }
      final recipientUid = participants.firstWhere(
        (participant) => participant != uid,
      );
      final unreadCounts = <String, int>{
        for (final participant in participants)
          participant:
              ((current.data()?['unreadCounts'] as Map?)?[participant] as num?)
                  ?.toInt() ??
              0,
      };
      unreadCounts[recipientUid] = unreadCounts[recipientUid]! + 1;
      transaction.set(message, {
        'senderUid': uid,
        'text': messageText,
        'createdAt': FieldValue.serverTimestamp(),
        if (imageId != null) 'imageId': imageId,
        if (imageUrl != null) 'imageUrl': imageUrl,
      });
      transaction.update(conversation, {
        'lastMessage': messageText,
        'lastMessageId': message.id,
        'lastMessageAt': FieldValue.serverTimestamp(),
        'lastSenderUid': uid,
        'unreadCounts': unreadCounts,
        'hiddenFor': <String>[],
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> hideConversation(String conversationId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to delete a chat.');
    await _conversations.doc(conversationId).update({
      'hiddenFor': FieldValue.arrayUnion([uid]),
    });
  }

  Future<void> markConversationRead(String conversationId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final reference = _conversations.doc(conversationId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      if (!snapshot.exists) return;
      final data = snapshot.data()!;
      final participants = List<String>.from(data['participants'] as List);
      if (!participants.contains(uid)) return;
      final counts = <String, int>{
        for (final participant in participants)
          participant:
              ((data['unreadCounts'] as Map?)?[participant] as num?)?.toInt() ??
              0,
      };
      if (counts[uid] == 0) return;
      counts[uid] = 0;
      transaction.update(reference, {'unreadCounts': counts});
    });
  }

  Stream<int> watchUnreadCount() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(0);
    return watchConversations().map(
      (conversations) => conversations.fold<int>(
        0,
        (total, conversation) => total + conversation.unreadFor(uid),
      ),
    );
  }

  static String conversationIdFor(String firstUid, String secondUid) {
    final pair = [firstUid, secondUid]..sort();
    return base64Url
        .encode(utf8.encode('${pair[0]}\u0000${pair[1]}'))
        .replaceAll('=', '');
  }

  Future<void> deleteAuthoredMessages(String uid) async {
    final conversations = await _conversations
        .where('participants', arrayContains: uid)
        .get();
    for (final conversation in conversations.docs) {
      final messages = conversation.reference.collection('messages');
      final authored = await messages.where('senderUid', isEqualTo: uid).get();
      if (authored.docs.isEmpty) continue;
      final imageIds = [
        for (final doc in authored.docs)
          if (doc.data()['imageId'] is String) doc.data()['imageId'] as String,
      ];

      for (var start = 0; start < authored.docs.length; start += 450) {
        final batch = _firestore.batch();
        final end = (start + 450).clamp(0, authored.docs.length);
        for (final message in authored.docs.sublist(start, end)) {
          batch.delete(message.reference);
        }
        await batch.commit();
      }
      for (final imageId in imageIds) {
        await DriveService.instance.deleteSharedImage(imageId);
      }

      final latest = await messages
          .orderBy('createdAt', descending: true)
          .limit(1)
          .get();
      final latestMessage = latest.docs.firstOrNull;
      final participants = List<String>.from(
        conversation.data()['participants'] as List,
      );
      final currentCounts = conversation.data()['unreadCounts'] as Map? ?? {};
      final unreadCounts = {
        for (final participant in participants)
          participant: (currentCounts[participant] as num?)?.toInt() ?? 0,
      };
      final batch = _firestore.batch();
      batch.update(conversation.reference, {
        'lastMessage': latestMessage?.data()['text'] as String? ?? '',
        'lastMessageId': latestMessage?.id ?? '',
        'lastSenderUid': latestMessage?.data()['senderUid'] as String? ?? '',
        'lastMessageAt':
            latestMessage?.data()['createdAt'] as Timestamp? ??
            FieldValue.serverTimestamp(),
        'unreadCounts': unreadCounts,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    }
  }

  Future<void> deleteAccountData(String uid) async {
    await deleteAuthoredMessages(uid);
    await _profiles.doc(uid).delete();
  }
}
