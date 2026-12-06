import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/ft_service_booking.dart';
import '../../../data/repositories/ft_services_repository.dart';
import '../../workspace/workspace_record.dart';
import '../../workspace/workspace_views.dart';
import '../../workspace/workspace_preferences.dart';
import '../../workspace/customize_workspace_sheet.dart';

class AdminHiresScreen extends StatefulWidget {
  const AdminHiresScreen({super.key});

  @override
  State<AdminHiresScreen> createState() => _AdminHiresScreenState();
}

class _AdminHiresScreenState extends State<AdminHiresScreen> {
  final _repository = FtServicesRepository();
  late Future<List<FtServiceBooking>> _bookings;
  String _filter = 'all';
  WorkspaceView _view = WorkspaceView.list;
  WorkspacePreferences _preferences = const WorkspacePreferences(
      view: 'list',
      moduleOrder: ['operations'],
      collapsed: {},
      density: WorkspaceDensity.comfortable);
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _reload();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final id = Supabase.instance.client.auth.currentUser?.id;
    if (id == null) return;
    final value = await WorkspacePreferencesStore.load(
        account: id,
        workspace: 'admin',
        defaults: const ['operations'],
        view: 'list');
    if (mounted)
      setState(() {
        _preferences = value;
        _view = WorkspaceView.values.firstWhere(
            (item) => item.name == value.view,
            orElse: () => WorkspaceView.list);
      });
  }

  Future<void> _setView(WorkspaceView view) async {
    setState(() => _view = view);
    final id = Supabase.instance.client.auth.currentUser?.id;
    if (id != null) {
      _preferences = WorkspacePreferences(
          view: view.name,
          moduleOrder: _preferences.moduleOrder,
          collapsed: _preferences.collapsed,
          density: _preferences.density);
      await WorkspacePreferencesStore.save(
          account: id, workspace: 'admin', value: _preferences);
    }
  }

  void _customize() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CustomizeWorkspaceSheet(
          initial: _preferences,
          onSave: (value) async {
            final id = Supabase.instance.client.auth.currentUser?.id;
            if (id != null)
              await WorkspacePreferencesStore.save(
                  account: id, workspace: 'admin', value: value);
            if (mounted)
              setState(() {
                _preferences = value;
                _view = WorkspaceView.values.firstWhere(
                    (item) => item.name == value.view,
                    orElse: () => WorkspaceView.list);
              });
          }));

  void _reload() => _bookings = _repository.adminSearchBookings(
        status: _filter == 'all' ? null : _filter,
        search: _search.text.trim().isEmpty ? null : _search.text.trim(),
      );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Hire operations'), actions: [
          IconButton(
              onPressed: _customize, icon: const Icon(Icons.tune_rounded))
        ]),
        body: FutureBuilder<List<FtServiceBooking>>(
          future: _bookings,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                  child: Text('Hire requests unavailable: ${snapshot.error}'));
            }
            final all = snapshot.data ?? const <FtServiceBooking>[];
            final bookings = all;
            final records = bookings
                .map((booking) => WorkspaceRecord(
                      id: booking.id,
                      type: WorkspaceRecordType.booking,
                      title: booking.serviceName ?? 'Equipment hire',
                      subtitle: '${booking.quantity} item(s)',
                      reference: booking.bookingReference ?? booking.id,
                      status: booking.status,
                      start: booking.startTime,
                      end: booking.endTime,
                      destination: '/admin/hires/${booking.id}',
                      icon: Icons.handyman_outlined,
                    ))
                .toList();
            return RefreshIndicator(
              onRefresh: () async => setState(_reload),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  WorkspaceViewSwitcher(value: _view, onChanged: _setView),
                  if (_view != WorkspaceView.overview &&
                      _view != WorkspaceView.list)
                    SizedBox(
                        height: 520,
                        child: WorkspaceRecordViews(
                            records: records,
                            view: _view,
                            density: _preferences.density,
                            onViewChanged: _setView)),
                  DropdownButtonFormField<String>(
                    value: _filter,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: const [
                      DropdownMenuItem(
                          value: 'all', child: Text('All statuses')),
                      DropdownMenuItem(value: 'draft', child: Text('Draft')),
                      DropdownMenuItem(
                          value: 'pending_payment',
                          child: Text('Pending payment')),
                      DropdownMenuItem(
                          value: 'pending_review',
                          child: Text('Pending review')),
                      DropdownMenuItem(
                          value: 'approved', child: Text('Approved')),
                      DropdownMenuItem(value: 'active', child: Text('Active')),
                      DropdownMenuItem(
                          value: 'completed', child: Text('Completed')),
                      DropdownMenuItem(
                          value: 'cancelled', child: Text('Cancelled')),
                    ],
                    onChanged: (value) {
                      setState(() => _filter = value ?? 'all');
                      _reload();
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      labelText: 'Booking reference or requirements',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.search),
                        onPressed: () => setState(_reload),
                      ),
                    ),
                    onSubmitted: (_) => setState(_reload),
                  ),
                  const SizedBox(height: 16),
                  if (bookings.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 48),
                      child: Center(
                          child: Text('No hire requests require review.')),
                    ),
                  ...bookings.map((booking) => Card(
                        elevation: 0,
                        child: ListTile(
                          title: Text(booking.serviceName ?? 'Equipment hire'),
                          subtitle: Text(
                            '${booking.bookingReference ?? booking.id}\n'
                            '${booking.quantity} item(s) · ${_date(booking.startTime)} – ${_date(booking.endTime)}',
                          ),
                          isThreeLine: true,
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () =>
                              context.push('/admin/hires/${booking.id}'),
                        ),
                      )),
                ],
              ),
            );
          },
        ),
      );

  String _date(DateTime value) =>
      '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}

class AdminHireDetailScreen extends StatefulWidget {
  const AdminHireDetailScreen({super.key, required this.bookingId});
  final String bookingId;

  @override
  State<AdminHireDetailScreen> createState() => _AdminHireDetailScreenState();
}

class _AdminHireDetailScreenState extends State<AdminHireDetailScreen> {
  final _repository = FtServicesRepository();
  late Future<FtServiceBooking?> _booking;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _booking = _repository.getBooking(widget.bookingId);
  }

  Future<void> _review(String decision) async {
    setState(() => _working = true);
    try {
      await _repository.adminReview(
          bookingId: widget.bookingId, decision: decision);
      if (mounted) context.pop();
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Booking update failed: $error')));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Hire request')),
        body: FutureBuilder<FtServiceBooking?>(
          future: _booking,
          builder: (context, snapshot) {
            final booking = snapshot.data;
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (booking == null)
              return const Center(
                  child: Text('This booking is unavailable or unauthorized.'));
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(booking.serviceName ?? 'Equipment hire',
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                Text('Reference: ${booking.bookingReference ?? booking.id}'),
                Text('Customer: ${booking.customerId ?? 'Unavailable'}'),
                Text('Status: ${booking.status}'),
                Text('Quantity: ${booking.quantity}'),
                Text('Dates: ${booking.startTime} – ${booking.endTime}'),
                if ((booking.notes ?? '').isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const Text('Customer requirements',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  Text(booking.notes!),
                ],
                const SizedBox(height: 28),
                if (booking.status == 'pending_review')
                  Row(children: [
                    Expanded(
                        child: OutlinedButton(
                      onPressed: _working ? null : () => _review('reject'),
                      child: const Text('Reject'),
                    )),
                    const SizedBox(width: 12),
                    Expanded(
                        child: FilledButton(
                      onPressed: _working ? null : () => _review('approve'),
                      child: Text(_working ? 'Updating…' : 'Approve'),
                    )),
                  ]),
                if (booking.status == 'approved' ||
                    booking.status == 'pending_review')
                  OutlinedButton.icon(
                    onPressed: () =>
                        context.push('/admin/quotations/new/${booking.id}'),
                    icon: const Icon(Icons.request_quote_outlined),
                    label: const Text('Prepare quotation'),
                  ),
                const SizedBox(height: 12),
                const Text(
                    'Quotation creation is unavailable until the authoritative quotation contract is deployed.',
                    textAlign: TextAlign.center),
              ],
            );
          },
        ),
      );
}
