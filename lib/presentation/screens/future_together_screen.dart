import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/future_together.dart';
import '../../data/repositories/social_repository.dart';

class FutureTogetherScreen extends StatefulWidget {
  const FutureTogetherScreen(
      {super.key, required this.repository, this.eventId});
  final SocialRepository repository;
  final String? eventId;

  @override
  State<FutureTogetherScreen> createState() => _FutureTogetherScreenState();
}

class _FutureTogetherScreenState extends State<FutureTogetherScreen> {
  late Future<List<FutureTogetherInvitation>> _future;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() => _future =
      widget.repository.discoverFutureTogether(eventId: widget.eventId);

  Future<void> _showCreate() async {
    if (widget.eventId == null || widget.eventId!.isEmpty) return;
    final message = TextEditingController();
    var type = 'buddy';
    var covered = false;
    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
                title: const Text('Who wants to go with me?'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    items: const [
                      DropdownMenuItem(
                          value: 'buddy', child: Text('Find an event buddy')),
                      DropdownMenuItem(
                          value: 'everything_on_me',
                          child: Text('Everything on me')),
                      DropdownMenuItem(
                          value: 'friends_together',
                          child: Text('Friends going together')),
                    ],
                    onChanged: (value) =>
                        setDialogState(() => type = value ?? type),
                  ),
                  TextField(
                      controller: message,
                      maxLines: 3,
                      decoration: const InputDecoration(
                          hintText: 'Add a personal message')),
                  if (type == 'everything_on_me')
                    CheckboxListTile(
                      value: covered,
                      onChanged: (value) =>
                          setDialogState(() => covered = value ?? false),
                      title:
                          const Text('I intend to cover the companion ticket'),
                      contentPadding: EdgeInsets.zero,
                    ),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () async {
                        if (message.text.trim().isEmpty) return;
                        await widget.repository.createFutureTogetherInvitation(
                          eventId: widget.eventId!,
                          invitationType: type,
                          message: message.text.trim(),
                          expiresAt: DateTime.now()
                              .toUtc()
                              .add(const Duration(days: 7)),
                          ticketsCovered: covered,
                        );
                        if (dialogContext.mounted)
                          Navigator.pop(dialogContext, true);
                      },
                      child: const Text('Publish invitation')),
                ],
              )),
    );
    message.dispose();
    if (created == true && mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Future Together')),
        floatingActionButton: widget.eventId == null
            ? null
            : FloatingActionButton.extended(
                onPressed: _showCreate,
                icon: const Icon(Icons.add),
                label: const Text('Invite someone')),
        body: FutureBuilder<List<FutureTogetherInvitation>>(
          future: _future,
          builder: (context, snapshot) {
            if (!snapshot.hasData &&
                snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError)
              return Center(
                  child: Text('Invitations unavailable: ${snapshot.error}'));
            final invitations = (snapshot.data ?? const []).where((item) {
              final q = _query.trim().toLowerCase();
              return q.isEmpty ||
                  item.message.toLowerCase().contains(q) ||
                  item.invitationType.contains(q);
            }).toList();
            return Column(children: [
              Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    onChanged: (value) => setState(() => _query = value),
                    decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Find an event companion',
                        suffixIcon: Icon(Icons.clear)),
                  )),
              Expanded(
                  child: invitations.isEmpty
                      ? const Center(
                          child: Text('No invitations available yet.'))
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: invitations.length,
                          itemBuilder: (context, index) => _InvitationCard(
                              invitation: invitations[index],
                              onInterest: () async {
                                await widget.repository.respondToFutureTogether(
                                    invitations[index].id);
                                if (mounted) setState(_reload);
                              }))),
            ]);
          },
        ),
      );
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard({required this.invitation, required this.onInterest});
  final FutureTogetherInvitation invitation;
  final VoidCallback onInterest;
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  invitation.invitationType == 'everything_on_me'
                      ? 'Everything on me!'
                      : 'Who wants to go with me?',
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, color: AppColors.purple)),
              const SizedBox(height: 8),
              Text(invitation.message),
              const SizedBox(height: 8),
              Text(
                  '${invitation.capacity} companion place(s) · expires ${invitation.expiresAt.toLocal()}'),
              if (invitation.ticketsCovered)
                const Text(
                    'Ticket coverage is offered, subject to confirmation.',
                    style: TextStyle(color: AppColors.textMuted)),
              Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                      onPressed: onInterest,
                      child: const Text('I’m interested'))),
            ])),
      );
}
