import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/organizer_repository.dart';
import '../../workspace/workspace_record.dart';
import '../../workspace/workspace_views.dart';
import '../../workspace/workspace_preferences.dart';
import '../../workspace/customize_workspace_sheet.dart';

class OrganizerWorkspaceScreen extends StatefulWidget {
  const OrganizerWorkspaceScreen({super.key, required this.authRepository});
  final AuthRepository authRepository;
  @override
  State<OrganizerWorkspaceScreen> createState() =>
      _OrganizerWorkspaceScreenState();
}

class _OrganizerWorkspaceScreenState extends State<OrganizerWorkspaceScreen> {
  late final OrganizerRepository _repository;
  late Future<List<Map<String, dynamic>>> _future;
  WorkspaceView _view = WorkspaceView.overview;
  WorkspacePreferences _preferences = const WorkspacePreferences(
      view: 'overview',
      moduleOrder: ['portfolio'],
      collapsed: {},
      density: WorkspaceDensity.comfortable);
  @override
  void initState() {
    super.initState();
    _repository = OrganizerRepository(authRepository: widget.authRepository);
    _future = _repository.getMyEvents();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final id = widget.authRepository.user?.id;
    if (id == null) return;
    final value = await WorkspacePreferencesStore.load(
        account: id, workspace: 'organizer', defaults: const ['portfolio']);
    if (mounted)
      setState(() {
        _preferences = value;
        _view = WorkspaceView.values.firstWhere(
            (item) => item.name == value.view,
            orElse: () => WorkspaceView.overview);
      });
  }

  Future<void> _setView(WorkspaceView view) async {
    setState(() => _view = view);
    final id = widget.authRepository.user?.id;
    if (id != null) {
      _preferences = WorkspacePreferences(
          view: view.name,
          moduleOrder: _preferences.moduleOrder,
          collapsed: _preferences.collapsed,
          density: _preferences.density);
      await WorkspacePreferencesStore.save(
          account: id, workspace: 'organizer', value: _preferences);
    }
  }

  void _customize() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CustomizeWorkspaceSheet(
          initial: _preferences,
          onSave: (value) async {
            final id = widget.authRepository.user?.id;
            if (id != null)
              await WorkspacePreferencesStore.save(
                  account: id, workspace: 'organizer', value: value);
            if (mounted)
              setState(() {
                _preferences = value;
                _view = WorkspaceView.values.firstWhere(
                    (item) => item.name == value.view,
                    orElse: () => WorkspaceView.overview);
              });
          }));

  List<WorkspaceRecord> _records(List<Map<String, dynamic>> rows) => rows
      .map((event) {
        final id = event['id']?.toString() ?? '';
        final status = event['status']?.toString() ?? 'draft';
        final start = DateTime.tryParse(event['starts_at']?.toString() ?? '') ??
            DateTime.tryParse('${event['date'] ?? ''} ${event['time'] ?? ''}');
        return WorkspaceRecord(
          id: id,
          type: WorkspaceRecordType.event,
          title: event['title']?.toString() ??
              event['name']?.toString() ??
              'Untitled event',
          subtitle:
              event['venue_name']?.toString() ?? event['venue']?.toString(),
          reference: id,
          status: status,
          start: start,
          imageUrl: event['image_url']?.toString(),
          destination: '/organizer/events/$id',
          icon: Icons.event_outlined,
        );
      })
      .where((record) => record.id.isNotEmpty)
      .toList(growable: false);

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Organizer Space'), actions: [
          IconButton(
              onPressed: _customize, icon: const Icon(Icons.tune_rounded)),
          IconButton(
              onPressed: () => context.push('/organizer/events/new'),
              icon: const Icon(Icons.add_rounded))
        ]),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError)
              return Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Your event portfolio is unavailable.'),
                TextButton(
                    onPressed: () =>
                        setState(() => _future = _repository.getMyEvents()),
                    child: const Text('Retry'))
              ]));
            final records = _records(snapshot.data ?? const []);
            return Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Event portfolio',
                          style: TextStyle(
                              fontSize: 24, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text('${records.length} authorized organizer record(s)',
                          style: const TextStyle(color: AppColors.textMuted)),
                      const SizedBox(height: 12),
                      Expanded(
                          child: WorkspaceRecordViews(
                              records: records,
                              view: _view,
                              density: _preferences.density,
                              onViewChanged: _setView)),
                    ]));
          },
        ),
      );
}
