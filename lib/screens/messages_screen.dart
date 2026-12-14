import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../services/drive_service.dart';
import '../services/messaging_repository.dart';
import '../services/shared_media_repository.dart';

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  final _searchController = TextEditingController();
  late Future<List<PublicProfile>> _people;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _people = Future.value(const []);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _search(String value) {
    final query = value.trim();
    setState(() {
      _query = query;
      _people = query.length < 2
          ? Future.value(const [])
          : MessagingRepository.instance.searchPeople(query);
    });
  }

  Future<void> _openChat(PublicProfile profile) async {
    try {
      final id = await MessagingRepository.instance.getOrCreateConversation(
        profile.uid,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(conversationId: id, peer: profile),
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

  Future<void> _deleteChat(ChatConversation conversation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete chat?'),
        content: const Text(
          'This removes the chat from your inbox. The other person will still have their copy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await MessagingRepository.instance.hideConversation(conversation.id);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete chat: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      body: StreamBuilder<List<ChatConversation>>(
        stream: MessagingRepository.instance.watchConversations(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('Could not load messages: ${snapshot.error}'),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final conversations = snapshot.data ?? const <ChatConversation>[];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _searchController,
                onChanged: _search,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Find someone by name',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_query.length >= 2) ...[
                const SizedBox(height: 12),
                FutureBuilder<List<PublicProfile>>(
                  future: _people,
                  builder: (context, peopleSnapshot) {
                    if (peopleSnapshot.hasError) {
                      return Text(
                        'Could not search users: ${peopleSnapshot.error}',
                      );
                    }
                    if (peopleSnapshot.connectionState ==
                        ConnectionState.waiting) {
                      return const LinearProgressIndicator();
                    }
                    final people = peopleSnapshot.data ?? const [];
                    if (people.isEmpty) {
                      return const ListTile(title: Text('No users found.'));
                    }
                    return Column(
                      children: [
                        for (final person in people)
                          ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.person_outline),
                            ),
                            title: Text(person.displayName),
                            trailing: const Icon(Icons.chat_bubble_outline),
                            onTap: () => _openChat(person),
                          ),
                      ],
                    );
                  },
                ),
              ],
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 20, 4, 8),
                child: Text(
                  'Your conversations',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
                ),
              ),
              if (conversations.isEmpty)
                const ListTile(
                  title: Text(
                    'No conversations yet. Search for someone to start one.',
                  ),
                )
              else
                for (final conversation in conversations)
                  _ConversationTile(
                    conversation: conversation,
                    onTap: (profile) => _openChat(profile),
                    onDelete: _deleteChat,
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.onTap,
    required this.onDelete,
  });

  final ChatConversation conversation;
  final ValueChanged<PublicProfile> onTap;
  final ValueChanged<ChatConversation> onDelete;

  @override
  Widget build(BuildContext context) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final unread = conversation.unreadFor(currentUid);
    return FutureBuilder<PublicProfile?>(
      future: MessagingRepository.instance.getProfile(
        conversation.participants.firstWhere(
          (participant) => participant != currentUid,
          orElse: () => '',
        ),
      ),
      builder: (context, snapshot) {
        final profile = snapshot.data;
        if (profile == null) {
          return ListTile(
            contentPadding: const EdgeInsets.only(left: 16, right: 0),
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: Text(snapshot.hasError ? 'Profile unavailable' : 'Loading…'),
            subtitle: Text(conversation.lastMessage),
            trailing: PopupMenuButton<String>(
              tooltip: 'Chat options',
              onSelected: (value) {
                if (value == 'delete') onDelete(conversation);
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'delete', child: Text('Delete chat')),
              ],
            ),
          );
        }
        return ListTile(
          contentPadding: const EdgeInsets.only(left: 16, right: 0),
          leading: const CircleAvatar(child: Icon(Icons.person_outline)),
          title: Text(profile.displayName),
          subtitle: Text(
            conversation.lastMessage.isEmpty
                ? 'Start a conversation'
                : conversation.lastMessage,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (unread > 0)
                CircleAvatar(
                  radius: 12,
                  backgroundColor: const Color(0xFF1E7F4F),
                  child: Text(
                    '$unread',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              PopupMenuButton<String>(
                tooltip: 'Chat options',
                onSelected: (value) {
                  if (value == 'delete') onDelete(conversation);
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'delete', child: Text('Delete chat')),
                ],
              ),
            ],
          ),
          onTap: () => onTap(profile),
        );
      },
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.peer,
  });

  final String conversationId;
  final PublicProfile peer;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  Uint8List? _imageBytes;
  bool _sending = false;
  String? _lastMarkedMessageId;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    final image = _imageBytes;
    if ((text.isEmpty && image == null) || _sending) return;
    setState(() => _sending = true);
    SharedDriveImage? uploadedImage;
    try {
      uploadedImage = image == null
          ? null
          : await DriveService.instance.uploadSharedImage(
              image,
              fileName: 'chat_${DateTime.now().microsecondsSinceEpoch}.jpg',
            );
      await MessagingRepository.instance.sendMessage(
        widget.conversationId,
        text,
        imageId: uploadedImage?.id,
        imageUrl: uploadedImage?.url,
      );
      uploadedImage = null;
      _controller.clear();
      if (mounted) setState(() => _imageBytes = null);
    } catch (error) {
      if (uploadedImage != null) {
        await DriveService.instance.deleteSharedImage(uploadedImage.id);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send message: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickImage() async {
    final sourceName = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
          ],
        ),
      ),
    );
    if (sourceName == null) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: sourceName == 'camera'
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 60,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > DriveService.maxSharedImageBytes) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Choose an image smaller than 400 KB.'),
            ),
          );
        }
        return;
      }
      if (mounted) setState(() => _imageBytes = bytes);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not select image: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.peer.displayName)),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: MessagingRepository.instance.watchMessages(
                widget.conversationId,
              ),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Could not load conversation: ${snapshot.error}',
                    ),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final messages = snapshot.data ?? const <ChatMessage>[];
                final myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
                if (messages.isNotEmpty &&
                    messages.first.senderUid != myUid &&
                    messages.first.id != _lastMarkedMessageId) {
                  _lastMarkedMessageId = messages.first.id;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    MessagingRepository.instance
                        .markConversationRead(widget.conversationId)
                        .catchError((Object error) {
                          debugPrint('Could not update read status: $error');
                        });
                  });
                }
                if (messages.isEmpty) {
                  return const Center(child: Text('Say hello to get started.'));
                }
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final mine = message.senderUid == myUid;
                    return Align(
                      alignment: mine
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 300),
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: mine
                              ? const Color(0xFFDDF2E2)
                              : const Color(0xFFF0F1EE),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (message.imageId != null) ...[
                              _SharedImage(message.imageId!, message.imageUrl),
                              if (message.text.isNotEmpty)
                                const SizedBox(height: 6),
                            ],
                            if (message.text.isNotEmpty) Text(message.text),
                            const SizedBox(height: 3),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Text(
                                MaterialLocalizations.of(context)
                                    .formatTimeOfDay(
                                      TimeOfDay.fromDateTime(
                                        message.createdAt.toLocal(),
                                      ),
                                    ),
                                style: TextStyle(
                                  color: mine
                                      ? const Color(0xFF52705D)
                                      : const Color(0xFF68737A),
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (_imageBytes != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      _imageBytes!,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Image ready to send')),
                  IconButton(
                    tooltip: 'Remove image',
                    onPressed: _sending
                        ? null
                        : () => setState(() => _imageBytes = null),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 2,
                      maxLength: 2000,
                      decoration: InputDecoration(
                        hintText: 'Message…',
                        counterText: '',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(
                            color: Color(0xFFD8DEDA),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(
                            color: Color(0xFF16834A),
                          ),
                        ),
                        suffixIcon: Align(
                          alignment: Alignment.bottomRight,
                          child: IconButton(
                            tooltip: 'Attach image',
                            onPressed: _sending ? null : _pickImage,
                            icon: const Icon(Icons.image_outlined),
                          ),
                        ),
                        suffixIconConstraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 42,
                        ),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Send message',
                    onPressed: _sending ? null : _send,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(10),
                    icon: _sending
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SharedImage extends StatelessWidget {
  const _SharedImage(this.imageId, this.imageUrl);

  final String imageId;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    if (imageUrl == null && imageId.startsWith('-')) {
      return FutureBuilder(
        future: SharedMediaRepository.instance.loadImage(imageId),
        builder: (context, snapshot) => _frame(
          snapshot.data == null
              ? const Center(child: Icon(Icons.broken_image_outlined))
              : Image.memory(snapshot.data!, fit: BoxFit.cover),
        ),
      );
    }
    return _frame(
      Image.network(
        imageUrl ?? DriveService.sharedImageUrl(imageId),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            const Center(child: Text('Image is unavailable')),
      ),
    );
  }

  Widget _frame(Widget child) => ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: SizedBox(width: 220, height: 180, child: child),
  );
}
