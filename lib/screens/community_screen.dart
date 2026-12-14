import 'dart:async';

import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart' hide Thumb;

import '../data/catalog_helpers.dart';
import '../services/community_repository.dart';
import '../services/drive_service.dart';
import '../services/shared_media_repository.dart';
import '../data/market_data.dart';
import '../services/market_repository.dart';
import '../services/messaging_repository.dart';
import '../services/profile_repository.dart';
import '../widgets/compose_post_sheet.dart';
import '../widgets/ui_kit.dart';
import 'messages_screen.dart';
import 'community_followers_screen.dart';

class _Post {
  const _Post({
    required this.id,
    required this.name,
    required this.time,
    required this.message,
    required this.kind,
    required this.categoryId,
    this.productId,
    this.mall,
    this.price,
    this.discountText,
    required this.likes,
    required this.comments,
    this.mine = false,
    this.liked = false,
    this.followed = false,
    this.authorUid = '',
    this.imageId,
    this.imageUrl,
  });

  final String id;
  final String name;
  final String time;
  final String message;
  final String kind; // 'deal' or 'discussion'
  final String categoryId;
  final String? productId;
  final String? mall;
  final double? price;
  final String? discountText;
  final int likes;
  final int comments;
  final bool mine;
  final bool liked;
  final bool followed;
  final String authorUid;
  final String? imageId;
  final String? imageUrl;
}

class _CommunityPostImage extends StatelessWidget {
  const _CommunityPostImage(this.imageId, this.imageUrl);

  final String imageId;
  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    if (imageUrl.isEmpty && imageId.startsWith('-')) {
      return FutureBuilder(
        future: SharedMediaRepository.instance.loadImage(imageId),
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          return bytes == null
              ? _unavailableImage()
              : _frame(Image.memory(bytes, fit: BoxFit.cover));
        },
      );
    }
    final url = imageUrl.isEmpty
        ? DriveService.sharedImageUrl(imageId)
        : imageUrl;
    return _frame(
      Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => _unavailableImage(),
      ),
    );
  }

  Widget _frame(Widget child) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: SizedBox(height: 220, width: double.infinity, child: child),
  );

  Widget _unavailableImage() => Container(
    height: 100,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0xFFF0F1EE),
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Text('Image is unavailable'),
  );
}

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  static const _tabs = ['Deals', 'Discussions', 'Following', 'Followers'];

  // Bundled example posts remain visible alongside live community posts.
  static const _seed = <_Post>[
    _Post(
      id: 'emma-headphones',
      name: 'Emma R.',
      time: '2h ago',
      kind: 'deal',
      categoryId: 'electronics',
      message: "Found this at Walmart — 25% off! Great deal if you're looking for headphones.",
      productId: 'sony-xm5',
      mall: 'Walmart',
      price: 349.99,
      discountText: '−25%',
      likes: 142,
      comments: 28,
      liked: true,
      followed: true,
    ),
    _Post(
      id: 'james-milk',
      name: 'James T.',
      time: '5h ago',
      kind: 'deal',
      categoryId: 'groceries',
      message: 'Milk 1L is \$1.89 at Target this week.',
      productId: 'milk-1l',
      mall: 'Target',
      price: 1.89,
      likes: 56,
      comments: 12,
      followed: true,
    ),
    _Post(
      id: 'sara-shoes',
      name: 'Sara K.',
      time: '1d ago',
      kind: 'deal',
      categoryId: 'fashion',
      message: 'Air Max 90 at Walmart is the cheapest I found.',
      productId: 'nike-air-max-90',
      mall: 'Walmart',
      price: 125.00,
      likes: 31,
      comments: 4,
    ),
    _Post(
      id: 'emma-discussion',
      name: 'Emma R.',
      time: '1h ago',
      kind: 'discussion',
      categoryId: 'electronics',
      message: 'Has anyone found a good deal on headphones lately? I am comparing a few options.',
      likes: 18,
      comments: 9,
      followed: true,
    ),
    _Post(
      id: 'james-discussion',
      name: 'James T.',
      time: '3h ago',
      kind: 'discussion',
      categoryId: 'groceries',
      message:
          'Which grocery store has the best prices for everyday essentials?',
      likes: 11,
      comments: 6,
      followed: true,
    ),
    _Post(
      id: 'omar-discussion',
      name: 'Omar H.',
      time: '2d ago',
      kind: 'discussion',
      categoryId: 'more',
      message: 'Is the 5L air fryer worth it for a family of four?',
      likes: 7,
      comments: 3,
    ),
  ];

  final _repo = PostRepository.instance;
  final _community = CommunityRepository.instance;
  int _tab = 0;
  String _category = 'all';
  final Set<String> _liked = {'emma-headphones'};
  final Set<String> _saved = {};
  final Set<String> _following = {};
  final Set<String> _followers = {};
  StreamSubscription<Set<String>>? _followingSubscription;
  StreamSubscription<Set<String>>? _followersSubscription;

  @override
  void initState() {
    super.initState();
    ProfileRepository.instance.load();
    _repo.load();
    MarketRepository.instance.load();
    _followingSubscription = _community.watchFollowingUids().listen((uids) {
      if (mounted) {
        setState(
          () => _following
            ..clear()
            ..addAll(uids),
        );
      }
    }, onError: (Object error) => debugPrint('Could not load follows: $error'));
    _followersSubscription = _community.watchFollowerUids().listen(
      (uids) {
        if (mounted) {
          setState(
            () => _followers
              ..clear()
              ..addAll(uids),
          );
        }
      },
      onError: (Object error) => debugPrint('Could not load followers: $error'),
    );
  }

  @override
  void dispose() {
    _followingSubscription?.cancel();
    _followersSubscription?.cancel();
    super.dispose();
  }

  Future<void> _toggleFollow(String uid, String name) async {
    final follow = !_following.contains(uid);
    setState(() {
      if (follow) {
        _following.add(uid);
      } else {
        _following.remove(uid);
      }
    });
    try {
      await CommunityRepository.instance.setFollowingUser(
        targetUid: uid,
        targetName: name,
        follow: follow,
      );
    } catch (e) {
      debugPrint('Saving follow failed: $e');
      if (mounted) {
        setState(() => follow ? _following.remove(uid) : _following.add(uid));
      }
    }
  }

  _Post _fromUser(UserPost p) => _Post(
    id: p.id,
    name: p.authorName.isEmpty ? 'You' : p.authorName,
    time: timeAgo(p.createdAt),
    message: p.message,
    kind: p.kind,
    categoryId: p.categoryId,
    productId: p.productId,
    mall: p.mall,
    price: p.price,
    likes: p.likes,
    comments: 0,
    mine:
        p.authorUid.isNotEmpty &&
        p.authorUid == FirebaseAuth.instance.currentUser?.uid,
    liked: p.liked,
    followed: true,
    authorUid: p.authorUid,
    imageId: p.imageId,
    imageUrl: p.imageUrl,
  );

  List<_Post> get _visible {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    final visiblePosts = <String, UserPost>{
      for (final p in _repo.communityPosts) p.id: p,
      if (currentUid != null)
        for (final p in _repo.posts)
          if (p.authorUid == currentUid) p.id: p,
    };
    Iterable<_Post> list = [
      for (final p in visiblePosts.values) _fromUser(p),
      ..._seed,
    ];
    if (_tab == 0) {
      list = list.where((p) => p.kind == 'deal');
    } else if (_tab == 1) {
      list = list.where((p) => p.kind == 'discussion');
    } else if (_tab == 2) {
      list = list.where((p) => _following.contains(p.authorUid));
    } else {
      list = list.where((p) => _followers.contains(p.authorUid));
    }
    if (_category != 'all') list = list.where((p) => p.categoryId == _category);
    return list.toList();
  }

  Future<void> _compose() async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showComposePostSheet(context);
    if (result == null || !mounted) return;
    final savedLocally = result.endsWith('_local');
    final kind = savedLocally ? result.substring(0, result.length - 6) : result;
    setState(() {
      _category = 'all';
      _tab = kind == 'deal' ? 0 : 1;
    });
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          savedLocally
              ? 'Saved on this device. Other users will see it after Firestore rules allow publishing.'
              : 'Posted. You can find it in ${kind == 'deal' ? 'Deals' : 'Discussions'}.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScreenFrame(
      title: 'Community',
      trailingWidth: 104,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Followers and following',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const CommunityFollowersScreen(),
              ),
            ),
            icon: const Icon(Icons.people_alt_outlined, color: kGreen),
          ),
          StreamBuilder<int>(
            stream: MessagingRepository.instance.watchUnreadCount(),
            initialData: 0,
            builder: (context, snapshot) {
              final unread = snapshot.data ?? 0;
              return IconButton(
                tooltip: unread > 0 ? 'Messages ($unread unread)' : 'Messages',
                onPressed: _openMessages,
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text(unread > 99 ? '99+' : '$unread'),
                  child: const Icon(Icons.forum_outlined, color: kGreen),
                ),
              );
            },
          ),
        ],
      ),
      fab: FloatingActionButton(
        onPressed: _compose,
        backgroundColor: kGreen,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add, size: 31),
      ),
      bottomBar: BottomNavigationBar(
        currentIndex: 2,
        onTap: _onNavigationTap,
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        elevation: 12,
        selectedItemColor: kGreen,
        unselectedItemColor: const Color(0xFF2B2B2B),
        selectedFontSize: 12,
        unselectedFontSize: 12,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.signal_cellular_alt_rounded),
            label: 'My Prices',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.people_outline),
            activeIcon: Icon(Icons.people),
            label: 'Community',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
      child: ListenableBuilder(
        listenable: Listenable.merge([
          _repo,
          _community,
          MarketRepository.instance,
        ]),
        builder: (context, _) {
          final posts = _visible;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F1F1),
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Row(
                    children: [
                      for (var i = 0; i < _tabs.length; i++)
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _tab = i),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(24),
                                gradient: _tab == i
                                    ? const LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color(0xFF27A85F),
                                          Color(0xFF078248),
                                        ],
                                      )
                                    : null,
                              ),
                              child: Text(
                                _tabs[i],
                                style: TextStyle(
                                  color: _tab == i ? Colors.white : kInk,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: 42,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final entry in [
                      ('all', 'All'),
                      for (final c in Cats.top) (c.id, c.name),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(entry.$2),
                          selected: _category == entry.$1,
                          onSelected: (_) =>
                              setState(() => _category = entry.$1),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: posts.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(32),
                          child: Text(
                            'No posts here yet. Tap + to write the first one.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: kMuted),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                        itemCount: posts.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => _card(posts[i]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _onNavigationTap(int index) {
    if (index == 0) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else if (index == 1) {
      Navigator.of(context).pushReplacementNamed('/my-prices');
    } else if (index == 3) {
      Navigator.of(context).pushReplacementNamed('/profile');
    }
  }

  Future<void> _openMessages() =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const MessagesScreen()));

  Widget _avatar(_Post post) {
    if (post.mine) {
      return ValueListenableBuilder<ProfileData>(
        valueListenable: ProfileRepository.instance.profile,
        builder: (context, profile, _) => _avatarImage(
          post,
          asset: 'assets/images/profile.png',
          profile: profile,
        ),
      );
    }

    final asset = switch (post.name) {
      'Emma R.' => 'assets/images/emma.png',
      'James T.' => 'assets/images/james.png',
      _ => 'assets/images/profile.png',
    };
    return _avatarImage(post, asset: asset);
  }

  Widget _avatarImage(
    _Post post, {
    required String asset,
    ProfileData? profile,
  }) {
    final color = post.mine ? kGreen : const Color(0xFFE7ECEF);
    final initial = profile?.initial ?? post.name[0].toUpperCase();
    final key = ValueKey('community-avatar-${post.id}');
    final avatarBytes = profile?.photo;
    final image = avatarBytes == null
        ? Image.asset(
            asset,
            key: key,
            width: 32,
            height: 32,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _avatarFallback(initial, color),
          )
        : Image.memory(
            avatarBytes,
            key: key,
            width: 32,
            height: 32,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _avatarFallback(initial, color),
          );
    return CircleAvatar(
      radius: 16,
      backgroundColor: color,
      child: ClipOval(child: image),
    );
  }

  Widget _avatarFallback(String initial, Color color) => Center(
    child: Text(
      initial,
      style: TextStyle(color: color == kGreen ? Colors.white : kGreen),
    ),
  );

  Widget _card(_Post p) {
    final saved = _saved.contains(p.id);
    final cat = Cats.byId(p.categoryId);

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _avatar(p),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          fit: FlexFit.loose,
                          child: Text(
                            p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: kInk,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (p.authorUid.isNotEmpty && !p.mine) ...[
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: () => _toggleFollow(p.authorUid, p.name),
                            child: Text(
                              _following.contains(p.authorUid)
                                  ? 'Following'
                                  : 'Follow',
                              style: const TextStyle(
                                color: kGreen,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                        if (cat != null) ...[
                          const SizedBox(width: 8),
                          Pill(cat.name, bg: cat.bg, fg: cat.fg),
                        ],
                      ],
                    ),
                    Wrap(
                      spacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          p.time,
                          style: const TextStyle(color: kMuted, fontSize: 11),
                        ),
                        if (p.authorUid.isNotEmpty && !p.mine)
                          InkWell(
                            onTap: () => _messageAuthor(p),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                'Message',
                                style: TextStyle(
                                  color: kGreen,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _showOptions(p),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.more_horiz, color: kInk, size: 22),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            p.message,
            style: const TextStyle(
              color: Colors.black,
              fontSize: 14,
              height: 1.25,
            ),
          ),
          if (p.imageId != null) ...[
            const SizedBox(height: 8),
            _CommunityPostImage(p.imageId!, p.imageUrl ?? ''),
          ],
          if (p.productId != null && kProductById[p.productId] != null) ...[
            const SizedBox(height: 9),
            _productBlock(p, kProductById[p.productId]!),
          ],
          const SizedBox(height: 5),
          Row(
            children: [
              _likeAction(p),
              const SizedBox(width: 18),
              CommunityCommentCount(
                postId: p.id,
                initialCount: p.comments,
                repository: _community,
                onTap: () => _showComments(p),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => setState(
                  () => saved ? _saved.remove(p.id) : _saved.add(p.id),
                ),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  saved ? Icons.bookmark : Icons.bookmark_border,
                  color: kInk,
                  size: 21,
                ),
              ),
              IconButton(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await Clipboard.setData(ClipboardData(text: p.message));
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Post text copied')),
                  );
                },
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.ios_share_rounded,
                  color: kInk,
                  size: 20,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _likeAction(_Post post) {
    if (post.authorUid.isEmpty) {
      final liked = _liked.contains(post.id);
      final likes = post.likes + (liked == post.liked ? 0 : (liked ? 1 : -1));
      return _action(
        liked ? Icons.favorite : Icons.favorite_border,
        liked ? const Color(0xFFFF4656) : kInk,
        '$likes',
        () => setState(() {
          if (liked) {
            _liked.remove(post.id);
          } else {
            _liked.add(post.id);
          }
        }),
      );
    }

    return StreamBuilder<bool>(
      stream: _repo.watchLiked(post.id),
      initialData: false,
      builder: (context, snapshot) {
        final liked = snapshot.data ?? false;
        final messenger = ScaffoldMessenger.of(context);
        return _action(
          liked ? Icons.favorite : Icons.favorite_border,
          liked ? const Color(0xFFFF4656) : kInk,
          '${post.likes}',
          () => _repo.toggleLike(post.id).catchError((Object error) {
            if (mounted) {
              messenger.showSnackBar(
                SnackBar(content: Text('Could not update like: $error')),
              );
            }
          }),
        );
      },
    );
  }

  Future<void> _messageAuthor(_Post post) async {
    try {
      final peer = await MessagingRepository.instance.getProfile(
        post.authorUid,
      );
      if (peer == null || !mounted) return;
      final conversationId = await MessagingRepository.instance
          .getOrCreateConversation(peer.uid);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              ChatScreen(conversationId: conversationId, peer: peer),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not open chat: $error')));
      }
    }
  }

  Widget _productBlock(_Post p, CatalogProduct product) {
    final cmp = MarketRepository.instance.compare(product);
    var discount = p.discountText;
    final worst = cmp.worst?.price;
    if (discount == null &&
        p.price != null &&
        worst != null &&
        p.price! < worst) {
      discount = '−${((worst - p.price!) / worst * 100).toStringAsFixed(0)}%';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F7F7),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          Thumb(
            image: product.image,
            icon: product.icon,
            size: 58,
            tint: product.category?.fg ?? kGreen,
            emoji: emojiForProduct(product),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kInk,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Row(
                  children: [
                    if (p.price != null)
                      Flexible(
                        child: Text(
                          money(p.price!),
                          style: const TextStyle(
                            color: Colors.black,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    if (discount != null) ...[
                      const SizedBox(width: 7),
                      Pill(discount),
                    ],
                  ],
                ),
                if (p.mall != null)
                  Row(
                    children: [
                      MallLogo(p.mall!, size: 16),
                      const SizedBox(width: 4),
                      Text(
                        p.mall!,
                        style: const TextStyle(
                          color: Color(0xFF526477),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _action(IconData icon, Color color, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 19),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFF26323A),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showOptions(_Post p) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListTile(
          leading: Icon(p.mine ? Icons.delete_outline : Icons.flag_outlined),
          title: Text(p.mine ? 'Delete post' : 'Report post'),
          onTap: () {
            Navigator.pop(ctx);
            if (p.mine) {
              _repo.delete(p.id);
            } else {
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Post reported')));
            }
          },
        ),
      ),
    );
  }

  void _showComments(_Post p) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CommunityCommentsSheet(
        postId: p.id,
        authorName: ProfileRepository.instance.profile.value.shortName,
        initialCount: p.comments,
        repository: _community,
      ),
    );
  }
}

class CommunityCommentCount extends StatelessWidget {
  const CommunityCommentCount({
    super.key,
    required this.postId,
    required this.initialCount,
    required this.repository,
    required this.onTap,
  });

  final String postId;
  final int initialCount;
  final CommunityCommentStore repository;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<PostComment>>(
    stream: repository.watchSharedComments(postId),
    builder: (context, snapshot) {
      final count = initialCount + (snapshot.data?.length ?? 0);
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.chat_bubble_outline,
                color: Color(0xFF526477),
                size: 19,
              ),
              const SizedBox(width: 5),
              Text(
                '$count',
                style: const TextStyle(
                  color: Color(0xFF26323A),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class CommunityCommentsSheet extends StatefulWidget {
  const CommunityCommentsSheet({
    super.key,
    required this.postId,
    required this.authorName,
    this.initialCount = 0,
    required this.repository,
  });

  final String postId;
  final String authorName;
  final int initialCount;
  final CommunityCommentStore repository;

  @override
  State<CommunityCommentsSheet> createState() => _CommunityCommentsSheetState();
}

class _CommunityCommentsSheetState extends State<CommunityCommentsSheet> {
  final _textController = TextEditingController();
  late final Stream<List<PostComment>> _comments;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _comments = widget.repository.watchSharedComments(widget.postId);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.repository.addComment(
        PostComment(
          id: widget.repository.newCommentId(widget.postId),
          postId: widget.postId,
          author: widget.authorName,
          text: text,
          createdAt: DateTime.now(),
        ),
      );
      _textController.clear();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not add comment: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.viewInsetsOf(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 12 + viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.62,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StreamBuilder<List<PostComment>>(
                stream: _comments,
                builder: (context, snapshot) => Text(
                  'Comments (${widget.initialCount + (snapshot.data?.length ?? 0)})',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              ValueListenableBuilder<String?>(
                valueListenable: widget.repository.commentSyncError,
                builder: (context, error, _) => error == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          error,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 12,
                          ),
                        ),
                      ),
              ),
              Expanded(
                child: StreamBuilder<List<PostComment>>(
                  stream: _comments,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: Text(
                          'Could not load comments: ${snapshot.error}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.red),
                        ),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final comments = snapshot.data!;
                    if (comments.isEmpty) {
                      return const Center(
                        child: Text(
                          'No comments yet. Be the first to comment.',
                          style: TextStyle(color: kMuted),
                        ),
                      );
                    }
                    return ListView.separated(
                      itemCount: comments.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final comment = comments[index];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    comment.author,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  comment.timeAgo,
                                  style: const TextStyle(
                                    color: kMuted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(comment.text),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _textController,
                minLines: 1,
                maxLines: 3,
                maxLength: 500,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  hintText: 'Write a comment...',
                  counterText: '',
                  suffixIcon: IconButton(
                    onPressed: _sending ? null : _submit,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded, color: kGreen),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
