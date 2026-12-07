import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/social_repository.dart';

class FutureTogetherConversationsScreen extends StatefulWidget {
  const FutureTogetherConversationsScreen(
      {super.key, required this.repository});
  final SocialRepository repository;
  @override
  State<FutureTogetherConversationsScreen> createState() =>
      _FutureTogetherConversationsScreenState();
}

class _FutureTogetherConversationsScreenState
    extends State<FutureTogetherConversationsScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() =>
      _future = widget.repository.getMyFutureTogetherConversations();
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Conversations')),
        body: FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (context, snapshot) {
              if (!snapshot.hasData)
                return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError)
                return Center(
                    child:
                        Text('Conversations unavailable: ${snapshot.error}'));
              final rows = snapshot.data!;
              if (rows.isEmpty)
                return const Center(
                    child: Text(
                        'Accepted Future Together conversations appear here.'));
              return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    return Card(
                        child: ListTile(
                      leading:
                          const CircleAvatar(child: Icon(Icons.forum_outlined)),
                      title: Text(row['event_title']?.toString() ??
                          'Event conversation'),
                      subtitle: Text(row['last_message']?.toString() ??
                          'Start coordinating your experience.'),
                      trailing: row['unread_count'] == null
                          ? null
                          : Badge(label: Text('${row['unread_count']}')),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => FutureTogetherChatScreen(
                                  repository: widget.repository,
                                  conversationId: row['id'].toString(),
                                  title: row['event_title']?.toString() ??
                                      'Event chat'))).then((_) {
                        if (mounted) setState(_reload);
                      }),
                    ));
                  });
            }),
      );
}

class FutureTogetherChatScreen extends StatefulWidget {
  const FutureTogetherChatScreen(
      {super.key,
      required this.repository,
      required this.conversationId,
      required this.title});
  final SocialRepository repository;
  final String conversationId;
  final String title;
  @override
  State<FutureTogetherChatScreen> createState() =>
      _FutureTogetherChatScreenState();
}

class _FutureTogetherChatScreenState extends State<FutureTogetherChatScreen> {
  final _composer = TextEditingController();
  late Future<List<Map<String, dynamic>>> _future;
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  List<Map<String, dynamic>> _messages = [];
  bool _sending = false;
  @override
  void initState() {
    super.initState();
    _future = _load();
    _subscribe();
    unawaited(widget.repository
        .markFutureTogetherMessagesRead(widget.conversationId));
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await widget.repository
        .getFutureTogetherMessages(widget.conversationId);
    if (mounted) setState(() => _messages = rows);
    return rows;
  }

  void _subscribe() => _subscription = widget.repository
          .watchFutureTogetherMessages(widget.conversationId)
          .listen((rows) {
        if (mounted) setState(() => _messages = rows);
      });
  @override
  void dispose() {
    _subscription?.cancel();
    _composer.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _composer.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    _composer.clear();
    try {
      await widget.repository.sendFutureTogetherMessage(
          conversationId: widget.conversationId,
          body: body,
          clientId: '${DateTime.now().microsecondsSinceEpoch}');
    } catch (_) {
      if (mounted) {
        _composer.text = body;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Message failed. Tap send to retry.')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title), actions: [
          IconButton(
              onPressed: () => _shareWhatsApp(context),
              icon: const Icon(Icons.phone_outlined))
        ]),
        body: Column(children: [
          Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                  future: _future,
                  builder: (context, snapshot) => ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(16),
                      itemCount: _messages.length,
                      itemBuilder: (_, index) {
                        final message = _messages[_messages.length - index - 1];
                        return Align(
                            alignment: Alignment.centerLeft,
                            child: Card(
                                color: AppColors.surface,
                                child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Text(
                                        message['body']?.toString() ?? ''))));
                      }))),
          SafeArea(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  child: Row(children: [
                    Expanded(
                        child: TextField(
                            controller: _composer,
                            minLines: 1,
                            maxLines: 4,
                            decoration:
                                const InputDecoration(hintText: 'Message'))),
                    IconButton(
                        onPressed: _sending ? null : _send,
                        icon: const Icon(Icons.send))
                  ])))
        ]),
      );
  Future<void> _shareWhatsApp(BuildContext context) async {
    final controller = TextEditingController();
    final number = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
                title: const Text('Share WhatsApp contact'),
                content: TextField(
                    controller: controller,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(hintText: '+263...')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () =>
                          Navigator.pop(dialogContext, controller.text.trim()),
                      child: const Text('Share'))
                ]));
    controller.dispose();
    if (number == null ||
        number.isEmpty ||
        !RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(number)) {
      if (number != null && mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Use an international number such as +263...')));
      return;
    }
    await widget.repository
        .shareFutureTogetherWhatsApp(widget.conversationId, number);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text(
              'WhatsApp contact shared with this conversation only.'),
          action: SnackBarAction(
              label: 'Copy',
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: number)))));
      final uri = Uri.parse('https://wa.me/${number.substring(1)}');
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
