import 'package:flutter/material.dart';

enum WorkspaceRecordType { event, booking, quotation, ticket, notification }

class WorkspaceRecord {
  const WorkspaceRecord({
    required this.id,
    required this.type,
    required this.title,
    required this.status,
    required this.destination,
    this.subtitle,
    this.reference,
    this.start,
    this.end,
    this.imageUrl,
    this.icon = Icons.circle_outlined,
  });
  final String id;
  final WorkspaceRecordType type;
  final String title;
  final String status;
  final String destination;
  final String? subtitle;
  final String? reference;
  final DateTime? start;
  final DateTime? end;
  final String? imageUrl;
  final IconData icon;
}
