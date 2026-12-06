import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import 'workspace_record.dart';
import 'workspace_preferences.dart';

enum WorkspaceView { overview, list, board, calendar, agenda }

List<WorkspaceRecord> workspaceRecordsByStatus(
        List<WorkspaceRecord> records, String status) =>
    records.where((record) => record.status == status).toList(growable: false);

class WorkspaceViewSwitcher extends StatelessWidget {
  const WorkspaceViewSwitcher(
      {super.key, required this.value, required this.onChanged});
  final WorkspaceView value;
  final ValueChanged<WorkspaceView> onChanged;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final view in WorkspaceView.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                  label:
                      Text(view.name[0].toUpperCase() + view.name.substring(1)),
                  selected: view == value,
                  onSelected: (_) => onChanged(view)),
            )
        ]),
      );
}

class WorkspaceRecordViews extends StatefulWidget {
  const WorkspaceRecordViews(
      {super.key,
      required this.records,
      required this.view,
      required this.onViewChanged,
      this.density = WorkspaceDensity.comfortable});
  final List<WorkspaceRecord> records;
  final WorkspaceView view;
  final ValueChanged<WorkspaceView> onViewChanged;
  final WorkspaceDensity density;
  @override
  State<WorkspaceRecordViews> createState() => _WorkspaceRecordViewsState();
}

class _WorkspaceRecordViewsState extends State<WorkspaceRecordViews> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _selected;
  @override
  Widget build(BuildContext context) => Column(children: [
        WorkspaceViewSwitcher(
            value: widget.view, onChanged: widget.onViewChanged),
        const SizedBox(height: 12),
        Expanded(
            child: switch (widget.view) {
          WorkspaceView.overview => _list(),
          WorkspaceView.list => _list(),
          WorkspaceView.board => _board(),
          WorkspaceView.calendar => _calendar(),
          WorkspaceView.agenda => _agenda(),
        }),
      ]);

  Widget _list() => widget.records.isEmpty
      ? const Center(child: Text('No records match this view.'))
      : ListView.separated(
          itemCount: widget.records.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (_, i) => _tile(widget.records[i]));

  Widget _tile(WorkspaceRecord record) => Padding(
        padding: EdgeInsets.symmetric(
            vertical: widget.density == WorkspaceDensity.compact ? 0 : 5),
        child: ListTile(
          leading: record.imageUrl == null
              ? Icon(record.icon, color: AppColors.purple)
              : CircleAvatar(backgroundImage: NetworkImage(record.imageUrl!)),
          title:
              Text(record.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
              [
                if (record.reference != null) record.reference!,
                if (record.subtitle != null) record.subtitle!,
                if (record.start != null) _date(record.start!)
              ].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis),
          trailing: Chip(label: Text(record.status)),
          onTap: () => context.push(record.destination),
        ),
      );

  Widget _board() {
    final statuses = widget.records.map((r) => r.status).toSet().toList();
    if (statuses.isEmpty)
      return const Center(child: Text('No records to organize.'));
    return ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: statuses.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final status = statuses[i];
          final records = workspaceRecordsByStatus(widget.records, status);
          return SizedBox(
              width: 270,
              child: Card(
                  elevation: 0,
                  color: AppColors.surfaceMuted,
                  child: Padding(
                      padding: EdgeInsets.all(
                          widget.density == WorkspaceDensity.compact ? 6 : 10),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('$status · ${records.length}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900)),
                            const SizedBox(height: 8),
                            Expanded(
                                child: ListView(
                                    children: records
                                        .map((record) =>
                                            Card(child: _tile(record)))
                                        .toList()))
                          ]))));
        });
  }

  Widget _calendar() {
    final first = DateTime(_month.year, _month.month, 1);
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final offset = first.weekday - 1;
    final selectedRecords = _selected == null
        ? const <WorkspaceRecord>[]
        : widget.records
            .where((r) =>
                r.start != null && DateUtils.isSameDay(r.start, _selected))
            .toList();
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        IconButton(
            onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month - 1)),
            icon: const Icon(Icons.chevron_left)),
        Text('${_month.year}-${_month.month.toString().padLeft(2, '0')}',
            style: const TextStyle(fontWeight: FontWeight.w900)),
        IconButton(
            onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month + 1)),
            icon: const Icon(Icons.chevron_right))
      ]),
      Expanded(
          child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7),
              itemCount: offset + days,
              itemBuilder: (_, index) {
                if (index < offset) return const SizedBox.shrink();
                final day = index - offset + 1;
                final date = DateTime(_month.year, _month.month, day);
                final count = widget.records
                    .where((r) =>
                        r.start != null && DateUtils.isSameDay(r.start, date))
                    .length;
                return InkWell(
                    onTap: () => setState(() => _selected = date),
                    child: Container(
                        margin: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                            color: DateUtils.isSameDay(date, _selected)
                                ? AppColors.purple.withValues(alpha: .15)
                                : null,
                            border: Border.all(
                                color: DateUtils.isSameDay(date, DateTime.now())
                                    ? AppColors.purple
                                    : Colors.transparent),
                            borderRadius: BorderRadius.circular(8)),
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('$day'),
                              if (count > 0)
                                Text('$count',
                                    style: const TextStyle(
                                        fontSize: 11, color: AppColors.purple))
                            ])));
              })),
      if (_selected != null)
        SizedBox(
            height: 120,
            child: selectedRecords.isEmpty
                ? const Center(child: Text('No records on this date.'))
                : ListView(children: selectedRecords.map(_tile).toList()))
    ]);
  }

  Widget _agenda() {
    final records = [...widget.records]..sort((a, b) =>
        (a.start ?? DateTime(9999)).compareTo(b.start ?? DateTime(9999)));
    return _listWith(records);
  }

  Widget _listWith(List<WorkspaceRecord> records) => records.isEmpty
      ? const Center(child: Text('No scheduled records.'))
      : ListView(children: [
          for (final record in records)
            Padding(
                padding: const EdgeInsets.only(bottom: 8), child: _tile(record))
        ]);
  String _date(DateTime value) => '${value.month}/${value.day}';
}
