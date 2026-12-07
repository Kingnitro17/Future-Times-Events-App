import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/ft_service_booking.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/ft_services_repository.dart';
import '../../../data/repositories/notification_repository.dart';
import '../../../data/repositories/social_repository.dart';
import '../../../data/repositories/ticket_repository.dart';
import '../../../data/repositories/service_quotation_repository.dart';
import '../../workspace/workspace_record.dart';
import '../../workspace/workspace_views.dart';
import '../../workspace/workspace_preferences.dart';
import '../../workspace/customize_workspace_sheet.dart';

class PersonalWorkspaceScreen extends StatefulWidget {
  const PersonalWorkspaceScreen({super.key, required this.authRepository});
  final AuthRepository authRepository;
  @override
  State<PersonalWorkspaceScreen> createState() =>
      _PersonalWorkspaceScreenState();
}

class _PersonalWorkspaceScreenState extends State<PersonalWorkspaceScreen> {
  late Future<List<dynamic>> _future;
  WorkspaceView _view = WorkspaceView.overview;
  WorkspacePreferences _preferences = const WorkspacePreferences(
      view: 'overview',
      moduleOrder: ['today', 'records'],
      collapsed: {},
      density: WorkspaceDensity.comfortable);
  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _reload();
  }

  void _reload() {
    _future = _loadData();
  }

  Future<List<dynamic>> _loadData() async {
    final bookings = await FtServicesRepository().myBookings(limit: 30);
    final quotations = <dynamic>[];
    final quotationRepo = ServiceQuotationRepository();
    for (final booking in bookings.take(20)) {
      final quotation = await quotationRepo.latestForBooking(booking.id);
      if (quotation != null) quotations.add(quotation);
    }
    final results = await Future.wait<dynamic>([
      TicketRepository(authRepository: widget.authRepository).getMyTickets(),
      SocialRepository().incomingFriendRequests(),
      NotificationRepository().fetchNotifications(),
    ]);
    return [bookings, quotations, ...results];
  }

  Future<void> _loadPreferences() async {
    final id = widget.authRepository.user?.id;
    if (id == null) return;
    final value = await WorkspacePreferencesStore.load(
        account: id,
        workspace: 'personal',
        defaults: const ['today', 'records']);
    if (mounted)
      setState(() {
        _preferences = value;
        _view = WorkspaceView.values.firstWhere(
            (item) => item.name == value.view,
            orElse: () => WorkspaceView.overview);
      });
  }

  Future<void> _setView(WorkspaceView value) async {
    setState(() => _view = value);
    final id = widget.authRepository.user?.id;
    if (id != null) {
      _preferences = WorkspacePreferences(
          view: value.name,
          moduleOrder: _preferences.moduleOrder,
          collapsed: _preferences.collapsed,
          density: _preferences.density);
      await WorkspacePreferencesStore.save(
          account: id, workspace: 'personal', value: _preferences);
    }
  }

  void _customize() {
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => CustomizeWorkspaceSheet(
            initial: _preferences,
            onSave: (value) async {
              final id = widget.authRepository.user?.id;
              if (id != null)
                await WorkspacePreferencesStore.save(
                    account: id, workspace: 'personal', value: value);
              if (mounted)
                setState(() {
                  _preferences = value;
                  _view = WorkspaceView.values.firstWhere(
                      (item) => item.name == value.view,
                      orElse: () => WorkspaceView.overview);
                });
            }));
  }

  List<WorkspaceRecord> _records(List<dynamic> values) {
    final bookings = values[0] as List<FtServiceBooking>;
    final quotations = values[1] as List;
    final tickets = values[2] as List;
    final records = <WorkspaceRecord>[
      ...bookings.map((booking) => WorkspaceRecord(
          id: booking.id,
          type: WorkspaceRecordType.booking,
          title: booking.serviceName ?? 'Equipment hire',
          subtitle: '${booking.quantity} item(s) · ${booking.status}',
          reference: booking.bookingReference ?? booking.id,
          status: booking.status,
          start: booking.startTime,
          end: booking.endTime,
          destination: '/my-hires/${booking.id}',
          icon: Icons.handyman_outlined)),
      ...quotations.map((quotation) => WorkspaceRecord(
            id: quotation.id,
            type: WorkspaceRecordType.quotation,
            title: 'Quotation ${quotation.reference}',
            subtitle:
                '${quotation.currency} ${quotation.total.toStringAsFixed(2)} · deposit ${quotation.depositRequired.toStringAsFixed(2)}',
            reference: quotation.reference,
            status: quotation.isExpired && quotation.status == 'sent'
                ? 'expired'
                : quotation.status,
            start: quotation.expiresAt,
            destination: '/quotations/${quotation.id}',
            icon: Icons.request_quote_outlined,
          )),
      ...tickets.map((ticket) => WorkspaceRecord(
            id: ticket.id,
            type: WorkspaceRecordType.ticket,
            title: ticket.eventTitle,
            subtitle: '${ticket.ticketType} · ${ticket.status}',
            reference: ticket.ticketNumber,
            status: ticket.status,
            start: ticket.eventStart,
            imageUrl: ticket.imageUrl.isEmpty ? null : ticket.imageUrl,
            destination: '/wallet',
            icon: Icons.confirmation_number_outlined,
          )),
    ];
    return records;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Personal Space'), actions: [
        IconButton(onPressed: _customize, icon: const Icon(Icons.tune_rounded)),
        IconButton(
            onPressed: () => context.push('/notifications'),
            icon: const Icon(Icons.notifications_none_rounded))
      ]),
      body: FutureBuilder<List<dynamic>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError)
              return Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Personal records are unavailable.'),
                TextButton(
                    onPressed: () => setState(_reload),
                    child: const Text('Retry'))
              ]));
            final values = snapshot.data ?? const [];
            final records = _records(values);
            final requests = values[3] as List;
            final notifications = values[4] as List;
            return Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Today',
                          style: TextStyle(
                              fontSize: 24, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text(
                          '${requests.length} incoming request(s) · ${notifications.where((item) => !item.read).length} unread notification(s)',
                          style: const TextStyle(color: AppColors.textMuted)),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, children: [
                        ActionChip(
                            label: const Text('Tickets'),
                            onPressed: () => context.push('/tickets')),
                        ActionChip(
                            label: const Text('Network'),
                            onPressed: () => context.push('/network')),
                        ActionChip(
                            label: const Text('Discover'),
                            onPressed: () => context.push('/explore')),
                        ActionChip(
                            label: const Text('Future Together'),
                            onPressed: () => context.push('/future-together')),
                        ActionChip(
                            label: const Text('Conversations'),
                            onPressed: () =>
                                context.push('/future-together/conversations')),
                        ActionChip(
                            label: const Text('Manage invitations'),
                            onPressed: () =>
                                context.push('/future-together/manage'))
                      ]),
                      const SizedBox(height: 14),
                      Expanded(
                          child: WorkspaceRecordViews(
                              records: records,
                              view: _view,
                              density: _preferences.density,
                              onViewChanged: _setView))
                    ]));
          }));
}
