import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/repositories/auth_repository.dart';
import '../../services/roles/role_service.dart';
import '../../data/repositories/ft_services_repository.dart';
import '../../data/repositories/social_repository.dart';
import '../../data/repositories/notification_repository.dart';

/// Role-aware entry point for the Future Times workspace experiences.
///
/// This screen is intentionally a navigation layer: operational dashboards
/// remain the source of truth for their respective data and authorization.
class SpacesScreen extends StatefulWidget {
  const SpacesScreen({super.key, required this.authRepository});

  final AuthRepository authRepository;

  @override
  State<SpacesScreen> createState() => _SpacesScreenState();
}

class _SpacesScreenState extends State<SpacesScreen> {
  late Future<bool> _adminAccess;
  String _workspace = 'Personal';
  late final Future<void> _preferenceLoad;

  @override
  void initState() {
    super.initState();
    final userId = widget.authRepository.user?.id;
    _adminAccess = userId == null
        ? Future.value(false)
        : RoleService.instance.isSuperAdmin(userId);
    _preferenceLoad = _loadPreference(userId);
  }

  Future<void> _loadPreference(String? userId) async {
    if (userId == null) return;
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString('spaces.workspace.$userId');
    if (value != null && mounted) setState(() => _workspace = value);
  }

  Future<void> _selectWorkspace(String value) async {
    setState(() => _workspace = value);
    final userId = widget.authRepository.user?.id;
    if (userId != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('spaces.workspace.$userId', value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.authRepository.currentRole;
    final canOrganizer = role == 'host' ||
        role == 'event_manager' ||
        role == 'admin' ||
        role == 'super_admin';
    return FutureBuilder<bool>(
      future: _adminAccess,
      builder: (context, snapshot) {
        final canAdmin = snapshot.data == true;
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: const Text('Future Times Spaces'),
            actions: [
              IconButton(
                tooltip: 'Command palette',
                onPressed: () =>
                    _openCommandPalette(context, canOrganizer, canAdmin),
                icon: const Icon(Icons.search_rounded),
              ),
              IconButton(
                tooltip: 'Notifications',
                onPressed: () => context.push('/notifications'),
                icon: const Icon(Icons.notifications_none_rounded),
              ),
            ],
          ),
          body: FutureBuilder<void>(
            future: _preferenceLoad,
            builder: (context, _) => ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              children: [
                Text(
                  'Choose your space',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Your personal experience stays available wherever you work.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
                const SizedBox(height: 22),
                _workspaceSelector(
                    canOrganizer: canOrganizer, canAdmin: canAdmin),
                const SizedBox(height: 14),
                if (_workspace == 'Personal') _PersonalActionBlock(),
                if (_workspace == 'Admin' && canAdmin) _AdminActionBlock(),
                if (_workspace == 'Organizer' && canOrganizer)
                  _OrganizerActionBlock(),
                const SizedBox(height: 14),
                _SpaceCard(
                  title: 'Personal Space',
                  subtitle: 'Tickets, hires, schedule and your network',
                  icon: Icons.person_outline_rounded,
                  onTap: () => context.push('/personal/space'),
                  actions: [
                    _Action('My tickets', Icons.confirmation_number_outlined,
                        () => context.push('/tickets')),
                    _Action('My hires', Icons.handyman_outlined,
                        () => context.push('/my-hires')),
                    _Action('Network', Icons.people_outline_rounded,
                        () => context.push('/network')),
                    _Action('Saved events', Icons.bookmark_border_rounded,
                        () => context.push('/saved')),
                  ],
                ),
                if (canOrganizer) ...[
                  const SizedBox(height: 14),
                  _SpaceCard(
                    title: 'Organizer Space',
                    subtitle: 'Events, tickets, audience and operations',
                    icon: Icons.business_center_outlined,
                    onTap: () => context.push('/organizer/space'),
                    actions: [
                      _Action('Dashboard', Icons.dashboard_outlined,
                          () => context.push('/organizer')),
                      _Action('Events', Icons.event_outlined,
                          () => context.push('/organizer/events')),
                      _Action('Scan tickets', Icons.qr_code_scanner_outlined,
                          () => context.push('/organizer/scan')),
                      _Action('Services', Icons.handyman_outlined,
                          () => context.push('/ft-services')),
                    ],
                  ),
                ],
                if (canAdmin) ...[
                  const SizedBox(height: 14),
                  _SpaceCard(
                    title: 'Admin Space',
                    subtitle: 'Authorized operational command centre',
                    icon: Icons.admin_panel_settings_outlined,
                    onTap: () => context.push('/admin'),
                    actions: [
                      _Action('Inbox', Icons.inbox_outlined,
                          () => context.push('/admin')),
                      _Action('Reviews', Icons.rate_review_outlined,
                          () => context.push('/admin/reviews')),
                      _Action('Applications', Icons.assignment_outlined,
                          () => context.push('/admin/applications')),
                      _Action('Hire requests', Icons.handyman_outlined,
                          () => context.push('/admin/hires')),
                      _Action('Users', Icons.people_outline_rounded,
                          () => context.push('/admin/users')),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _workspaceSelector(
          {required bool canOrganizer, required bool canAdmin}) =>
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          _workspaceChip('Personal', Icons.person_outline_rounded),
          if (canOrganizer)
            _workspaceChip('Organizer', Icons.business_center_outlined),
          if (canAdmin)
            _workspaceChip('Admin', Icons.admin_panel_settings_outlined),
        ]),
      );

  void _openCommandPalette(
      BuildContext context, bool canOrganizer, bool canAdmin) {
    final commands = <_WorkspaceCommand>[
      const _WorkspaceCommand(
          'Discover events', Icons.explore_outlined, '/explore'),
      const _WorkspaceCommand(
          'Future AI discovery', Icons.auto_awesome, '/explore'),
      const _WorkspaceCommand(
          'My tickets', Icons.confirmation_number_outlined, '/tickets'),
      const _WorkspaceCommand('My hires', Icons.handyman_outlined, '/my-hires'),
      const _WorkspaceCommand(
          'Network', Icons.people_outline_rounded, '/network'),
      const _WorkspaceCommand(
          'Notifications', Icons.notifications_none_rounded, '/notifications'),
      if (canOrganizer) ...[
        const _WorkspaceCommand(
            'Organizer events', Icons.event_outlined, '/organizer/events'),
        const _WorkspaceCommand(
            'Create event', Icons.add_rounded, '/organizer/events/new'),
        const _WorkspaceCommand(
            'Scanner', Icons.qr_code_scanner_outlined, '/organizer/scan'),
      ],
      if (canAdmin) ...[
        const _WorkspaceCommand(
            'Equipment operations', Icons.handyman_outlined, '/admin/hires'),
        const _WorkspaceCommand(
            'Quotation Studio', Icons.request_quote_outlined, '/admin/hires'),
        const _WorkspaceCommand(
            'Admin reviews', Icons.rate_review_outlined, '/admin/reviews'),
      ],
    ];
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) {
          var query = '';
          return StatefulBuilder(
              builder: (context, setSheetState) => Padding(
                    padding: EdgeInsets.only(
                        left: 16,
                        right: 16,
                        top: 16,
                        bottom: MediaQuery.of(context).viewInsets.bottom + 24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          autofocus: true,
                          decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: 'Search workspace commands'),
                          onChanged: (value) =>
                              setSheetState(() => query = value)),
                      ...commands
                          .where((command) => command.label
                              .toLowerCase()
                              .contains(query.toLowerCase()))
                          .map((command) => ListTile(
                              leading:
                                  Icon(command.icon, color: AppColors.purple),
                              title: Text(command.label),
                              onTap: () {
                                Navigator.pop(context);
                                this.context.push(command.route);
                              })),
                    ]),
                  ));
        });
  }

  Widget _workspaceChip(String value, IconData icon) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          avatar: Icon(icon, size: 17),
          label: Text('$value Space'),
          selected: _workspace == value,
          onSelected: (_) => _selectWorkspace(value),
        ),
      );
}

class _PersonalActionBlock extends StatelessWidget {
  @override
  Widget build(BuildContext context) => _LiveWorkspaceBlock(
        title: 'Today',
        icon: Icons.today_outlined,
        future: Future.wait<dynamic>([
          SocialRepository().incomingFriendRequests(),
          FtServicesRepository().myBookings(limit: 10),
          NotificationRepository().fetchNotifications(),
        ]),
        builder: (context, values) {
          final requests = values[0] as List;
          final hires = values[1] as List;
          final notifications = values[2] as List;
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${requests.length} incoming friend request(s)'),
                Text('${hires.length} saved hire record(s)'),
                Text(
                    '${notifications.where((item) => !item.read).length} unread notification(s)'),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  ActionChip(
                      label: const Text('Tickets'),
                      onPressed: () => context.push('/tickets')),
                  ActionChip(
                      label: const Text('My hires'),
                      onPressed: () => context.push('/my-hires')),
                  ActionChip(
                      label: const Text('Quotations'),
                      onPressed: () => context.push('/my-hires')),
                ]),
              ]);
        },
      );
}

class _AdminActionBlock extends StatelessWidget {
  @override
  Widget build(BuildContext context) => _LiveWorkspaceBlock(
        title: 'Action required',
        icon: Icons.inbox_outlined,
        future: FtServicesRepository().adminSearchBookings(limit: 20),
        builder: (context, bookings) =>
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${bookings.length} operational booking record(s) in this view'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            ActionChip(
                label: const Text('Operations list'),
                onPressed: () => context.push('/admin/hires')),
            ActionChip(
                label: const Text('Reviews'),
                onPressed: () => context.push('/admin/reviews')),
          ]),
        ]),
      );
}

class _OrganizerActionBlock extends StatelessWidget {
  @override
  Widget build(BuildContext context) => _WorkspaceModule(
        title: 'Organizer operations',
        icon: Icons.event_note_outlined,
        child: Wrap(spacing: 8, children: [
          ActionChip(
              label: const Text('Events'),
              onPressed: () => context.push('/organizer/events')),
          ActionChip(
              label: const Text('Create event'),
              onPressed: () => context.push('/organizer/events/new')),
          ActionChip(
              label: const Text('Check-in'),
              onPressed: () => context.push('/organizer/scan')),
          ActionChip(
              label: const Text('Services'),
              onPressed: () => context.push('/ft-services')),
        ]),
      );
}

class _LiveWorkspaceBlock extends StatelessWidget {
  const _LiveWorkspaceBlock(
      {required this.title,
      required this.icon,
      required this.future,
      required this.builder});
  final String title;
  final IconData icon;
  final Future<List<dynamic>> future;
  final Widget Function(BuildContext, List<dynamic>) builder;
  @override
  Widget build(BuildContext context) => _WorkspaceModule(
      title: title,
      icon: icon,
      child: FutureBuilder<List<dynamic>>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done)
              return const LinearProgressIndicator();
            if (snapshot.hasError)
              return Text('This module is unavailable. ${snapshot.error}');
            return builder(context, snapshot.data ?? const []);
          }));
}

class _WorkspaceModule extends StatelessWidget {
  const _WorkspaceModule(
      {required this.title, required this.icon, required this.child});
  final String title;
  final IconData icon;
  final Widget child;
  @override
  Widget build(BuildContext context) => Card(
      elevation: 0,
      color: AppColors.surface,
      child: ExpansionTile(
          leading: Icon(icon, color: AppColors.purple),
          title:
              Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
          initiallyExpanded: true,
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [child]));
}

class _SpaceCard extends StatelessWidget {
  const _SpaceCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    required this.actions,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final List<_Action> actions;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: AppColors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: AppColors.purple.withValues(alpha: .12),
                  child: Icon(icon, color: AppColors.purple),
                ),
                title: Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w900)),
                subtitle: Text(subtitle),
                trailing: IconButton(
                  tooltip: 'Open $title',
                  onPressed: onTap,
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
              ),
              const Divider(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: actions
                    .map((action) => ActionChip(
                          avatar: Icon(action.icon, size: 17),
                          label: Text(action.label),
                          onPressed: action.onTap,
                        ))
                    .toList(),
              ),
            ],
          ),
        ),
      );
}

class _Action {
  const _Action(this.label, this.icon, this.onTap);
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

class _WorkspaceCommand {
  const _WorkspaceCommand(this.label, this.icon, this.route);
  final String label;
  final IconData icon;
  final String route;
}
