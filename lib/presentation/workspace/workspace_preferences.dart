import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

enum WorkspaceDensity { comfortable, compact }

class WorkspacePreferences {
  const WorkspacePreferences(
      {required this.view,
      required this.moduleOrder,
      required this.collapsed,
      required this.density});
  final String view;
  final List<String> moduleOrder;
  final Set<String> collapsed;
  final WorkspaceDensity density;

  Map<String, dynamic> toJson() => {
        'view': view,
        'module_order': moduleOrder,
        'collapsed': collapsed.toList(),
        'density': density.name
      };
  factory WorkspacePreferences.fromJson(Map<String, dynamic> json,
      {required List<String> defaults}) {
    final saved = (json['module_order'] is List
            ? (json['module_order'] as List).whereType<String>()
            : const <String>[])
        .toList();
    final order = <String>[
      ...saved.where(defaults.contains),
      ...defaults.where((item) => !saved.contains(item))
    ];
    final collapsed = (json['collapsed'] is List
            ? (json['collapsed'] as List).whereType<String>()
            : const <String>[])
        .where(order.contains)
        .toSet();
    final densities = WorkspaceDensity.values
        .where((item) => item.name == json['density'])
        .toList();
    final density =
        densities.isEmpty ? WorkspaceDensity.comfortable : densities.first;
    return WorkspacePreferences(
        view: defaults.contains(json['view'])
            ? json['view'] as String
            : 'overview',
        moduleOrder: order,
        collapsed: collapsed,
        density: density);
  }
}

class WorkspacePreferencesStore {
  static String _key(String account, String workspace) =>
      'workspace.preferences.$account.$workspace';
  static Future<WorkspacePreferences> load(
      {required String account,
      required String workspace,
      required List<String> defaults,
      String view = 'overview'}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(account, workspace));
    if (raw == null)
      return WorkspacePreferences(
          view: view,
          moduleOrder: defaults,
          collapsed: const {},
          density: WorkspaceDensity.comfortable);
    try {
      return WorkspacePreferences.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
          defaults: defaults);
    } catch (_) {
      return WorkspacePreferences(
          view: view,
          moduleOrder: defaults,
          collapsed: const {},
          density: WorkspaceDensity.comfortable);
    }
  }

  static Future<void> save(
          {required String account,
          required String workspace,
          required WorkspacePreferences value}) async =>
      (await SharedPreferences.getInstance())
          .setString(_key(account, workspace), jsonEncode(value.toJson()));
  static Future<void> reset(
          {required String account, required String workspace}) async =>
      (await SharedPreferences.getInstance()).remove(_key(account, workspace));
}
