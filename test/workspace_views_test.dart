import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:future_times_events/presentation/workspace/workspace_record.dart';
import 'package:future_times_events/presentation/workspace/workspace_views.dart';

void main() {
  final records = [
    const WorkspaceRecord(
        id: '1',
        type: WorkspaceRecordType.booking,
        title: 'Draft',
        status: 'draft',
        destination: '/admin/hires/1'),
    const WorkspaceRecord(
        id: '2',
        type: WorkspaceRecordType.booking,
        title: 'Active',
        status: 'active',
        destination: '/admin/hires/2'),
    const WorkspaceRecord(
        id: '3',
        type: WorkspaceRecordType.booking,
        title: 'Draft 2',
        status: 'draft',
        destination: '/admin/hires/3'),
  ];

  test('board grouping preserves authoritative statuses and counts', () {
    expect(workspaceRecordsByStatus(records, 'draft').map((r) => r.id),
        ['1', '3']);
    expect(workspaceRecordsByStatus(records, 'active').single.id, '2');
    expect(workspaceRecordsByStatus(records, 'completed'), isEmpty);
  });

  test('calendar month calculations handle leap years', () {
    expect(DateUtils.getDaysInMonth(2028, DateTime.february), 29);
    expect(DateUtils.getDaysInMonth(2027, DateTime.february), 28);
  });
}
