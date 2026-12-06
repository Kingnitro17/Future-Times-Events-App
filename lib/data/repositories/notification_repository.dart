import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/social_models.dart';
import '../services/offline_store.dart';

class NotificationRepository extends ChangeNotifier {
  NotificationRepository({SupabaseClient? client, OfflineStore? offlineStore})
      : _client = client ?? Supabase.instance.client,
        _offlineStore = offlineStore ?? createOfflineStore();

  final SupabaseClient _client;
  final OfflineStore _offlineStore;
  Future<List<NotificationModel>>? _inFlight;
  List<NotificationModel> _notifications = [];
  bool _isLoading = false;
  String? _lastError;

  List<NotificationModel> get notifications => _notifications;
  bool get isLoading => _isLoading;
  String? get lastError => _lastError;
  int get unreadCount => _notifications.where((n) => !n.read).length;

  Future<List<NotificationModel>> fetchNotifications() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      _notifications = const [];
      _lastError = null;
      notifyListeners();
      return const [];
    }
    final pending = _inFlight;
    if (pending != null) return pending;
    final request = _fetchForUser(userId);
    _inFlight = request;
    try {
      return await request;
    } finally {
      if (identical(_inFlight, request)) _inFlight = null;
    }
  }

  Future<List<NotificationModel>> _fetchForUser(String userId) async {
    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      final rows = await _client
          .from('notifications')
          .select('*')
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(40)
          .timeout(const Duration(seconds: 15));

      _notifications = (rows as List)
          .map((row) =>
              NotificationModel.fromJson(Map<String, dynamic>.from(row as Map)))
          .toList();
      await _offlineStore.put(
        namespace: 'notifications',
        key: 'recent',
        userId: userId,
        payload: jsonEncode(rows),
      );
    } catch (e) {
      final raw = await _offlineStore.get(
          namespace: 'notifications', key: 'recent', userId: userId);
      if (raw != null) {
        try {
          final rows = jsonDecode(raw) as List<dynamic>;
          _notifications = rows
              .map((row) => NotificationModel.fromJson(
                  Map<String, dynamic>.from(row as Map)))
              .toList();
          _lastError = 'Showing saved notifications. Connect to refresh.';
        } catch (_) {
          _lastError = 'Notifications could not be loaded. Please try again.';
        }
      } else {
        _lastError = 'Notifications could not be loaded. Please try again.';
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
    return _notifications;
  }

  Future<void> markAsRead(String notificationId) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return;
      await _client
          .from('notifications')
          .update({
            'read': true,
            'read_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', notificationId)
          .eq('user_id', userId);
      _notifications = _notifications.map((n) {
        if (n.id == notificationId) {
          return NotificationModel(
            id: n.id,
            title: n.title,
            body: n.body,
            type: n.type,
            eventId: n.eventId,
            entityType: n.entityType,
            entityId: n.entityId,
            payload: n.payload,
            read: true,
            createdAt: n.createdAt,
          );
        }
        return n;
      }).toList();
      notifyListeners();
    } catch (e) {
      if (kDebugMode) debugPrint('[notifications] markAsRead error: $e');
      rethrow;
    }
  }

  Future<void> markAllAsRead() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || _notifications.every((item) => item.read)) return;
    await _client
        .from('notifications')
        .update({
          'read': true,
          'read_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('user_id', userId)
        .eq('read', false);
    _notifications = _notifications
        .map((n) => NotificationModel(
              id: n.id,
              title: n.title,
              body: n.body,
              type: n.type,
              eventId: n.eventId,
              entityType: n.entityType,
              entityId: n.entityId,
              payload: n.payload,
              read: true,
              createdAt: n.createdAt,
            ))
        .toList();
    notifyListeners();
  }

  Future<void> deleteNotification(String notificationId) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return;
      await _client
          .from('notifications')
          .delete()
          .eq('id', notificationId)
          .eq('user_id', userId);
      _notifications =
          _notifications.where((item) => item.id != notificationId).toList();
      notifyListeners();
    } catch (e) {
      if (kDebugMode) debugPrint('[notifications] delete error: $e');
      rethrow;
    }
  }
}
