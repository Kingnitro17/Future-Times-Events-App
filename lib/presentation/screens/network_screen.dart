import 'package:flutter/material.dart';
import 'dart:async';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/social_repository.dart';
import '../../data/models/social_models.dart';

class NetworkScreen extends StatefulWidget {
  const NetworkScreen({super.key, required this.repository});
  final SocialRepository repository;
  @override
  State<NetworkScreen> createState() => _NetworkScreenState();
}

class _NetworkScreenState extends State<NetworkScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _search = TextEditingController();
  List<Map<String, dynamic>> _incoming = const [];
  List<Map<String, dynamic>> _outgoing = const [];
  List<dynamic> _friends = const [];
  List<dynamic> _following = const [];
  List<UserProfileCard> _suggestedAttendees = const [];
  List<OrganizerModel> _suggestedOrganizers = const [];
  Timer? _searchDebounce;
  bool _loading = true;
  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final result = await Future.wait([
      widget.repository.incomingFriendRequests(),
      widget.repository.outgoingFriendRequests(),
      widget.repository.getFriends(),
      widget.repository.getFollowingOrganizers(),
      widget.repository.discoverAttendees(),
      widget.repository.discoverOrganizers(),
    ]);
    if (!mounted) return;
    setState(() {
      _incoming = result[0] as List<Map<String, dynamic>>;
      _outgoing = result[1] as List<Map<String, dynamic>>;
      _friends = result[2] as List<dynamic>;
      _following = result[3] as List<dynamic>;
      _suggestedAttendees = result[4] as List<UserProfileCard>;
      _suggestedOrganizers = result[5] as List<OrganizerModel>;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
            title: const Text('Network'),
            bottom: TabBar(
              controller: _tabs,
              tabs: const [
                Tab(text: 'Friends'),
                Tab(text: 'Requests'),
                Tab(text: 'Following'),
                Tab(text: 'Discover')
              ],
            )),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(controller: _tabs, children: [
                _friendsView(),
                _requestsView(),
                _followingView(),
                _discoverView()
              ]),
      );
  Widget _followingView() => _following.isEmpty
      ? const Center(child: Text('You are not following any organizers yet.'))
      : ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _following.length,
          itemBuilder: (_, index) {
            final organizer = _following[index];
            return ListTile(
              leading: const CircleAvatar(child: Icon(Icons.campaign_outlined)),
              title: Text(organizer.name.toString()),
              subtitle: const Text('Followed organizer'),
            );
          });
  Widget _friendsView() => _friends.isEmpty
      ? const Center(child: Text('No accepted friendships yet.'))
      : ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _friends.length,
          itemBuilder: (_, index) {
            final friend = _friends[index];
            return ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(friend.displayName.toString()),
              subtitle: const Text('Friend'),
            );
          });
  Widget _requestsView() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Incoming',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          ..._incoming.map((request) => ListTile(
                title: Text('Friend request from ' +
                    request['requester_id'].toString()),
                trailing: Wrap(children: [
                  IconButton(
                      icon: const Icon(Icons.check, color: AppColors.success),
                      onPressed: () async {
                        await widget.repository
                            .acceptFriendRequest(request['id'].toString());
                        _load();
                      }),
                  IconButton(
                      icon: const Icon(Icons.close, color: AppColors.error),
                      onPressed: () async {
                        await widget.repository
                            .declineFriendRequest(request['id'].toString());
                        _load();
                      }),
                ]),
              )),
          const SizedBox(height: 20),
          const Text('Outgoing',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          ..._outgoing.map((request) => ListTile(
                title: Text(
                    'Pending request to ' + request['recipient_id'].toString()),
                trailing: IconButton(
                    icon: const Icon(Icons.undo_rounded),
                    onPressed: () async {
                      await widget.repository
                          .cancelFriendRequest(request['id'].toString());
                      _load();
                    }),
              )),
        ],
      );
  Widget _discoverView() => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          TextField(
            controller: _search,
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search), hintText: 'Search people'),
            onChanged: (value) {
              _searchDebounce?.cancel();
              _searchDebounce =
                  Timer(const Duration(milliseconds: 300), () async {
                final users = value.trim().isEmpty
                    ? await widget.repository.discoverAttendees()
                    : await widget.repository.searchUsers(value);
                if (!mounted) return;
                setState(() => _suggestedAttendees = users);
              });
            },
          ),
          const SizedBox(height: 12),
          Expanded(
              child: ListView(children: [
            const Text('Discover attendees',
                style: TextStyle(fontWeight: FontWeight.w800)),
            ..._suggestedAttendees.map((user) => ListTile(
                title: Text(user.displayName),
                trailing: FilledButton(
                    onPressed: () async {
                      await widget.repository.sendFriendRequest(user.userId);
                      await _load();
                    },
                    child: const Text('Add friend')))),
            const SizedBox(height: 16),
            const Text('Discover organizers',
                style: TextStyle(fontWeight: FontWeight.w800)),
            ..._suggestedOrganizers.map((organizer) => ListTile(
                title: Text(organizer.name),
                subtitle: Text(organizer.location ?? ''),
                trailing: FilledButton(
                    onPressed: () async {
                      await widget.repository.followOrganizer(organizer.id);
                      await _load();
                    },
                    child: const Text('Follow')))),
          ])),
        ]),
      );
}
