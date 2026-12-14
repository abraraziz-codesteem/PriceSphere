import 'package:material_ui/material_ui.dart';

import '../services/community_repository.dart';

class CommunityFollowersScreen extends StatelessWidget {
  const CommunityFollowersScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Community'),
        bottom: const TabBar(
          tabs: [Tab(text: 'Followers'), Tab(text: 'Following')],
        ),
      ),
      body: const TabBarView(
        children: [
          _FollowList(followers: true),
          _FollowList(followers: false),
        ],
      ),
    ),
  );
}

class _FollowList extends StatelessWidget {
  const _FollowList({required this.followers});

  final bool followers;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<CommunityFollow>>(
    stream: followers
        ? CommunityRepository.instance.watchFollowers()
        : CommunityRepository.instance.watchFollowingUsers(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(child: Text('Could not load list: ${snapshot.error}'));
      }
      if (snapshot.connectionState == ConnectionState.waiting &&
          !snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final users = snapshot.data ?? const <CommunityFollow>[];
      if (users.isEmpty) {
        return Center(
          child: Text(
            followers
                ? 'No followers yet. Share posts to grow your community.'
                : 'You are not following anyone yet.',
            textAlign: TextAlign.center,
          ),
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: users.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final user = users[index];
          final initial = user.displayName.trim().isEmpty
              ? '?'
              : user.displayName.trim()[0].toUpperCase();
          return ListTile(
            leading: CircleAvatar(child: Text(initial)),
            title: Text(user.displayName),
          );
        },
      );
    },
  );
}
