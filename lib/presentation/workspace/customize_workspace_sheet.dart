import 'package:flutter/material.dart';
import 'workspace_preferences.dart';

class CustomizeWorkspaceSheet extends StatefulWidget {
  const CustomizeWorkspaceSheet(
      {super.key, required this.initial, required this.onSave});
  final WorkspacePreferences initial;
  final ValueChanged<WorkspacePreferences> onSave;
  @override
  State<CustomizeWorkspaceSheet> createState() =>
      _CustomizeWorkspaceSheetState();
}

class _CustomizeWorkspaceSheetState extends State<CustomizeWorkspaceSheet> {
  late List<String> _order;
  late Set<String> _collapsed;
  late WorkspaceDensity _density;
  @override
  void initState() {
    super.initState();
    _order = [...widget.initial.moduleOrder];
    _collapsed = {...widget.initial.collapsed};
    _density = widget.initial.density;
  }

  void _save() {
    widget.onSave(WorkspacePreferences(
        view: widget.initial.view,
        moduleOrder: _order,
        collapsed: _collapsed,
        density: _density));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
      child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Customize workspace',
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                SegmentedButton<WorkspaceDensity>(
                    segments: const [
                      ButtonSegment(
                          value: WorkspaceDensity.comfortable,
                          label: Text('Comfortable')),
                      ButtonSegment(
                          value: WorkspaceDensity.compact,
                          label: Text('Compact'))
                    ],
                    selected: {
                      _density
                    },
                    onSelectionChanged: (value) =>
                        setState(() => _density = value.first)),
                const SizedBox(height: 12),
                const Text('Modules',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                SizedBox(
                    height: 260,
                    child: ReorderableListView.builder(
                        itemCount: _order.length,
                        onReorderItem: (oldIndex, newIndex) => setState(() {
                              final item = _order.removeAt(oldIndex);
                              _order.insert(newIndex, item);
                            }),
                        itemBuilder: (_, index) {
                          final item = _order[index];
                          final hidden = _collapsed.contains(item);
                          return ListTile(
                            key: ValueKey(item),
                            leading: ReorderableDragStartListener(
                                index: index,
                                child: const Icon(Icons.drag_handle)),
                            title: Text(item),
                            trailing: IconButton(
                                tooltip: hidden
                                    ? 'Expand module'
                                    : 'Collapse module',
                                icon: Icon(hidden
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined),
                                onPressed: () => setState(() => hidden
                                    ? _collapsed.remove(item)
                                    : _collapsed.add(item))),
                          );
                        })),
                Row(children: [
                  TextButton(
                      onPressed: () {
                        setState(() {
                          _order = [...widget.initial.moduleOrder];
                          _collapsed.clear();
                          _density = WorkspaceDensity.comfortable;
                        });
                      },
                      child: const Text('Restore defaults')),
                  const Spacer(),
                  FilledButton(onPressed: _save, child: const Text('Done'))
                ])
              ])));
}
