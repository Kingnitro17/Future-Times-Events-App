import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:future_times_events/presentation/workspace/workspace_preferences.dart';

void main() {
  test('invalid and outdated module preferences recover safely', () {
    final value = WorkspacePreferences.fromJson(
        jsonDecode(
                '{"module_order":["old","tickets"],"collapsed":["old"],"density":"unknown","view":"bad"}')
            as Map<String, dynamic>,
        defaults: const ['tickets', 'hires']);
    expect(value.moduleOrder, ['tickets', 'hires']);
    expect(value.collapsed, isEmpty);
    expect(value.density, WorkspaceDensity.comfortable);
    expect(value.view, 'overview');
  });

  test('new modules append without destroying saved order', () {
    final value = WorkspacePreferences.fromJson({
      'module_order': ['hires'],
      'collapsed': [],
      'density': 'compact',
      'view': 'list'
    }, defaults: const [
      'tickets',
      'hires',
      'calendar'
    ]);
    expect(value.moduleOrder, ['hires', 'tickets', 'calendar']);
    expect(value.density, WorkspaceDensity.compact);
  });
}
