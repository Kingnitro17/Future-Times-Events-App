import 'package:flutter/material.dart';
import '../../data/repositories/social_repository.dart';
import 'future_together_conversations_screen.dart';

class FutureTogetherManagementScreen extends StatefulWidget {
  const FutureTogetherManagementScreen({super.key, required this.repository});
  final SocialRepository repository;
  @override
  State<FutureTogetherManagementScreen> createState() =>
      _FutureTogetherManagementScreenState();
}

class _FutureTogetherManagementScreenState
    extends State<FutureTogetherManagementScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late Future<List<Map<String, dynamic>>> _mine;
  late Future<List<Map<String, dynamic>>> _responses;
  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _reload();
  }

  void _reload() {
    _mine = widget.repository.getMyFutureTogetherInvitations();
    _responses = widget.repository.getFutureTogetherResponses();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: const Text('Future Together'),
          bottom: const TabBar(
              tabs: [Tab(text: 'My invitations'), Tab(text: 'Responses')])),
      body: TabBarView(
          controller: _tabs, children: [_mineView(), _responsesView()]));
  Widget _mineView() => FutureBuilder<List<Map<String, dynamic>>>(
      future: _mine,
      builder: (context, snapshot) {
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final rows = snapshot.data!;
        if (rows.isEmpty)
          return const Center(
              child: Text('You have not created an invitation yet.'));
        return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              final status = row['status']?.toString() ?? 'open';
              return Card(
                  child: ListTile(
                      title: Text(row['message']?.toString() ?? 'Invitation'),
                      subtitle: Text(status),
                      trailing: status == 'open'
                          ? TextButton(
                              onPressed: () async {
                                await widget.repository
                                    .cancelFutureTogetherInvitation(
                                        row['id'].toString());
                                if (mounted) setState(_reload);
                              },
                              child: const Text('Cancel'))
                          : null));
            });
      });
  Widget _responsesView() => FutureBuilder<List<Map<String, dynamic>>>(
      future: _responses,
      builder: (context, snapshot) {
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final rows = snapshot.data!;
        if (rows.isEmpty)
          return const Center(child: Text('No incoming interest yet.'));
        return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              return Card(
                  child: ListTile(
                      title: Text('Someone is interested'),
                      subtitle: Text(row['message']?.toString() ??
                          'They want to join your event.'),
                      trailing: Wrap(children: [
                        IconButton(
                            icon: const Icon(Icons.check),
                            onPressed: () async {
                              final conversation = await widget.repository
                                  .acceptFutureTogetherResponse(
                                      row['id'].toString());
                              if (!context.mounted) return;
                              Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => FutureTogetherChatScreen(
                                          repository: widget.repository,
                                          conversationId: conversation,
                                          title: 'Event conversation')));
                            }),
                        IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () async {
                              await widget.repository
                                  .declineFutureTogetherResponse(
                                      row['id'].toString());
                              if (mounted) setState(_reload);
                            })
                      ])));
            });
      });
}
