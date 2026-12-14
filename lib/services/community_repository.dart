import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart'
    show ChangeNotifier, ValueListenable, ValueNotifier, debugPrint;
import 'package:sqflite/sqflite.dart';

import 'app_database.dart';
import 'user_data_sync.dart';
import 'drive_service.dart';

/// Name and photo shown on the posts you write.
const String kMyName = 'Alex C.';
const String kMyAvatar = 'assets/images/profile.png';

/// A Community post (a deal or a discussion) saved on this phone.
class CommunityPost {
  final String id;
  final String author;
  final String avatar; // asset path
  final DateTime createdAt;
  final String text;
  final String category; // 'deal' or 'discussion'
  final bool following; // posted by someone the user follows
  final bool mine; // written by this user (can be deleted)

  // The deal attached to the post (all null for plain discussions).
  final String? dealProduct;
  final String? dealImage; // asset path
  final double? dealPrice;
  final int? dealDiscount; // percent off
  final String? dealStore;
  final String? dealStoreLogo; // asset path

  int likes;
  int comments;
  bool liked;
  bool saved;

  CommunityPost({
    required this.id,
    required this.author,
    required this.avatar,
    required this.createdAt,
    required this.text,
    this.category = 'deal',
    this.following = false,
    this.mine = false,
    this.dealProduct,
    this.dealImage,
    this.dealPrice,
    this.dealDiscount,
    this.dealStore,
    this.dealStoreLogo,
    this.likes = 0,
    this.comments = 0,
    this.liked = false,
    this.saved = false,
  });

  bool get hasDeal => dealProduct != null && dealPrice != null;

  /// "Just now", "5m ago", "2h ago", "3d ago" or the date.
  String get timeAgo => timeAgoFor(createdAt);

  Map<String, Object?> toMap() => {
    'id': id,
    'author': author,
    'avatar': avatar,
    'text': text,
    'category': category,
    'following': following ? 1 : 0,
    'mine': mine ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
    'deal_product': dealProduct,
    'deal_image': dealImage,
    'deal_price': dealPrice,
    'deal_discount': dealDiscount,
    'deal_store': dealStore,
    'deal_store_logo': dealStoreLogo,
    'likes': likes,
    'comments': comments,
    'liked': liked ? 1 : 0,
    'saved': saved ? 1 : 0,
  };

  factory CommunityPost.fromMap(Map<String, Object?> m) => CommunityPost(
    id: m['id'] as String,
    author: m['author'] as String,
    avatar: (m['avatar'] as String?) ?? '',
    text: m['text'] as String,
    category: (m['category'] as String?) ?? 'deal',
    following: (m['following'] as num?) == 1,
    mine: (m['mine'] as num?) == 1,
    createdAt: DateTime.parse(m['created_at'] as String),
    dealProduct: m['deal_product'] as String?,
    dealImage: m['deal_image'] as String?,
    dealPrice: (m['deal_price'] as num?)?.toDouble(),
    dealDiscount: (m['deal_discount'] as num?)?.toInt(),
    dealStore: m['deal_store'] as String?,
    dealStoreLogo: m['deal_store_logo'] as String?,
    likes: (m['likes'] as num?)?.toInt() ?? 0,
    comments: (m['comments'] as num?)?.toInt() ?? 0,
    liked: (m['liked'] as num?) == 1,
    saved: (m['saved'] as num?) == 1,
  );
}

/// A comment you wrote on a post.
class PostComment {
  final String id;
  final String postId;
  final String author;
  final String text;
  final DateTime createdAt;

  const PostComment({
    required this.id,
    required this.postId,
    required this.author,
    required this.text,
    required this.createdAt,
  });

  String get timeAgo => timeAgoFor(createdAt);

  Map<String, Object?> toMap() => {
    'id': id,
    'post_id': postId,
    'author': author,
    'text': text,
    'created_at': createdAt.toIso8601String(),
  };

  factory PostComment.fromMap(Map<String, Object?> m) => PostComment(
    id: m['id'] as String,
    postId: m['post_id'] as String,
    author: m['author'] as String,
    text: m['text'] as String,
    createdAt: m['created_at'] is Timestamp
        ? (m['created_at'] as Timestamp).toDate()
        : DateTime.parse(m['created_at'] as String),
  );
}

class CommunityFollow {
  const CommunityFollow({required this.uid, required this.displayName});

  final String uid;
  final String displayName;
}

abstract interface class CommunityCommentStore {
  ValueListenable<String?> get commentSyncError;
  Stream<List<PostComment>> watchSharedComments(String postId);
  String newCommentId(String postId);
  Future<void> addComment(PostComment comment);
}

/// "Just now", "5m ago", "2h ago", "3d ago" or the date.
String timeAgoFor(DateTime time) {
  final d = DateTime.now().difference(time);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  if (d.inDays < 7) return '${d.inDays}d ago';
  return '${time.day}/${time.month}/${time.year}';
}

/// Caches Community data locally and synchronizes it to the signed-in user's
/// Firestore subcollections: posts, followed names, and comments.
///
/// The tables are created automatically the first time they are needed
/// (CREATE TABLE IF NOT EXISTS), so the database version does not change.
/// These private records are not shared with other accounts.
class CommunityRepository extends ChangeNotifier
    implements CommunityCommentStore {
  CommunityRepository._() {
    for (final collection in [
      'community_posts',
      'community_follows',
      'community_comments',
    ]) {
      UserDataSync.instance.addCollectionListener(collection, notifyListeners);
    }
  }
  static final CommunityRepository instance = CommunityRepository._();

  static const _posts = 'community_posts';
  static const _follows = 'community_follows';
  static const _comments = 'community_comments';
  static const _publicPosts = 'community_posts';

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _publicFollows =>
      _firestore.collection('user_follows');
  @override
  final ValueNotifier<String?> commentSyncError = ValueNotifier<String?>(null);

  Future<Database>? _ready;

  Future<Database> _open() {
    return _ready ??= _init().catchError((Object e) {
      _ready = null; // try again next time
      debugPrint('Community database error: $e');
      throw e;
    });
  }

  Future<Database> _init() async {
    final db = await AppDatabase.instance.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_posts (
        id TEXT PRIMARY KEY,
        author TEXT NOT NULL,
        avatar TEXT,
        text TEXT NOT NULL,
        category TEXT NOT NULL,
        following INTEGER NOT NULL DEFAULT 0,
        mine INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        deal_product TEXT,
        deal_image TEXT,
        deal_price REAL,
        deal_discount INTEGER,
        deal_store TEXT,
        deal_store_logo TEXT,
        likes INTEGER NOT NULL DEFAULT 0,
        comments INTEGER NOT NULL DEFAULT 0,
        liked INTEGER NOT NULL DEFAULT 0,
        saved INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_follows (
        user_name TEXT PRIMARY KEY
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_comments (
        id TEXT PRIMARY KEY,
        post_id TEXT NOT NULL,
        author TEXT NOT NULL,
        text TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_${_comments}_post ON $_comments(post_id)',
    );
    return db;
  }

  // -------------------------------------------------------------- posts
  /// All posts, newest first.
  Future<List<CommunityPost>> load() async {
    final db = await _open();
    final rows = await db.query(_posts, orderBy: 'created_at DESC');
    return [for (final r in rows) CommunityPost.fromMap(r)];
  }

  Future<void> add(CommunityPost post) async {
    final db = await _open();
    await db.insert(
      _posts,
      post.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await UserDataSync.instance.upsert('community_posts', post.toMap());
    notifyListeners();
  }

  Future<void> setLiked(String id, bool liked, int likes) async {
    final db = await _open();
    await db.update(
      _posts,
      {'liked': liked ? 1 : 0, 'likes': likes},
      where: 'id = ?',
      whereArgs: [id],
    );
    final rows = await db.query(_posts, where: 'id = ?', whereArgs: [id]);
    if (rows.isNotEmpty) {
      await UserDataSync.instance.upsert('community_posts', rows.first);
    }
    notifyListeners();
  }

  Future<void> setSaved(String id, bool saved) async {
    final db = await _open();
    await db.update(
      _posts,
      {'saved': saved ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    final rows = await db.query(_posts, where: 'id = ?', whereArgs: [id]);
    if (rows.isNotEmpty) {
      await UserDataSync.instance.upsert('community_posts', rows.first);
    }
    notifyListeners();
  }

  /// Only posts written by the user can be deleted (their comments too).
  Future<void> delete(String id) async {
    final db = await _open();
    final comments = await db.query(
      _comments,
      columns: ['id'],
      where: 'post_id = ?',
      whereArgs: [id],
    );
    await db.delete(_posts, where: 'id = ? AND mine = 1', whereArgs: [id]);
    await db.delete(_comments, where: 'post_id = ?', whereArgs: [id]);
    await UserDataSync.instance.delete('community_posts', id);
    for (final comment in comments) {
      await UserDataSync.instance.delete(
        'community_comments',
        comment['id'] as String,
      );
    }
    notifyListeners();
  }

  Future<void> deleteAuthoredPublicPosts(String uid) async {
    final snapshot = await _firestore
        .collection(_publicPosts)
        .where('authorUid', isEqualTo: uid)
        .get();
    for (var start = 0; start < snapshot.docs.length; start += 450) {
      final batch = _firestore.batch();
      final end = (start + 450).clamp(0, snapshot.docs.length);
      for (final post in snapshot.docs.sublist(start, end)) {
        batch.delete(post.reference);
      }
      await batch.commit();
    }
    for (final doc in snapshot.docs) {
      final imageId = doc.data()['imageId'] as String?;
      if (imageId != null) {
        await DriveService.instance.deleteSharedImage(imageId);
      }
    }
  }

  // ------------------------------------------------------------ following
  Stream<Set<String>> watchFollowingUids() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(const <String>{});
    return _publicFollows
        .where('followerUid', isEqualTo: uid)
        .snapshots()
        .map(
          (snapshot) => {
            for (final doc in snapshot.docs) doc['followedUid'] as String,
          },
        );
  }

  Stream<Set<String>> watchFollowerUids() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(const <String>{});
    return _publicFollows
        .where('followedUid', isEqualTo: uid)
        .snapshots()
        .map(
          (snapshot) => {
            for (final doc in snapshot.docs) doc['followerUid'] as String,
          },
        );
  }

  Stream<List<CommunityFollow>> watchFollowingUsers() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(const []);
    return _publicFollows
        .where('followerUid', isEqualTo: uid)
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              CommunityFollow(
                uid: doc['followedUid'] as String,
                displayName:
                    doc['followedName'] as String? ?? 'PriceSphere member',
              ),
          ],
        );
  }

  Stream<List<CommunityFollow>> watchFollowers() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(const []);
    return _publicFollows
        .where('followedUid', isEqualTo: uid)
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              CommunityFollow(
                uid: doc['followerUid'] as String,
                displayName:
                    doc['followerName'] as String? ?? 'PriceSphere member',
              ),
          ],
        );
  }

  Future<void> setFollowingUser({
    required String targetUid,
    required String targetName,
    required bool follow,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Sign in to follow community members.');
    if (user.uid == targetUid) return;
    final reference = _publicFollows.doc('${user.uid}_$targetUid');
    if (!follow) {
      await reference.delete();
      return;
    }
    await reference.set({
      'followerUid': user.uid,
      'followerName': user.displayName ?? 'PriceSphere member',
      'followedUid': targetUid,
      'followedName': targetName,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deletePublicFollows(String uid) async {
    final outgoing = await _publicFollows
        .where('followerUid', isEqualTo: uid)
        .get();
    final incoming = await _publicFollows
        .where('followedUid', isEqualTo: uid)
        .get();
    final references = {
      for (final doc in outgoing.docs) doc.reference,
      for (final doc in incoming.docs) doc.reference,
    }.toList();
    for (var start = 0; start < references.length; start += 450) {
      final batch = _firestore.batch();
      final end = (start + 450).clamp(0, references.length);
      for (final reference in references.sublist(start, end)) {
        batch.delete(reference);
      }
      await batch.commit();
    }
  }

  // ------------------------------------------------------------- comments
  /// Shared comments on a feed post, oldest first.
  @override
  Stream<List<PostComment>> watchSharedComments(String postId) {
    if (Firebase.apps.isEmpty) return Stream.value(const []);
    return _firestore
        .collection(_publicPosts)
        .doc(postId)
        .collection('comments')
        .orderBy('created_at')
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              PostComment.fromMap({...doc.data(), 'id': doc.id}),
          ],
        );
  }

  @override
  String newCommentId(String postId) => _firestore
      .collection(_publicPosts)
      .doc(postId)
      .collection('comments')
      .doc()
      .id;

  /// Publishes a comment; Firestore's local cache shows it before server ack.
  @override
  Future<void> addComment(PostComment comment) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to comment.');

    final payload = <String, Object?>{
      ...comment.toMap(),
      'author_uid': uid,
      'created_at': Timestamp.fromDate(comment.createdAt),
    };
    commentSyncError.value = null;
    unawaited(
      _firestore
          .collection(_publicPosts)
          .doc(comment.postId)
          .collection('comments')
          .doc(comment.id)
          .set(payload)
          .then<void>((_) {
            commentSyncError.value = null;
          })
          .catchError((Object error, StackTrace stackTrace) {
            final message = 'Could not sync comment: $error';
            debugPrint(message);
            commentSyncError.value = message;
          }),
    );
  }

  /// Legacy comments cached on this device, oldest first.
  Future<List<PostComment>> loadComments(String postId) async {
    final db = await _open();
    final rows = await db.query(
      _comments,
      where: 'post_id = ?',
      whereArgs: [postId],
      orderBy: 'created_at ASC',
    );
    return [for (final r in rows) PostComment.fromMap(r)];
  }

  /// How many comments you wrote on each post: {postId: count}.
  Future<Map<String, int>> commentCounts() async {
    final db = await _open();
    final rows = await db.rawQuery(
      'SELECT post_id, COUNT(*) AS n FROM $_comments GROUP BY post_id',
    );
    return {
      for (final r in rows) r['post_id'] as String: (r['n'] as num).toInt(),
    };
  }

  /// Removes the people you follow and your comments.
  Future<void> clearAll() async {
    final db = await _open();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) await deletePublicFollows(uid);
    final follows = await db.query(_follows, columns: ['user_name']);
    final comments = await db.query(_comments, columns: ['id']);
    await db.delete(_follows);
    await db.delete(_comments);
    for (final row in follows) {
      await UserDataSync.instance.delete(
        'community_follows',
        row['user_name'] as String,
      );
    }
    for (final row in comments) {
      await UserDataSync.instance.delete(
        'community_comments',
        row['id'] as String,
      );
    }
    notifyListeners();
  }
}
