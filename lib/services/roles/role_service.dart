import 'package:supabase_flutter/supabase_flutter.dart';

class RoleService {
  RoleService._internal() : _client = Supabase.instance.client;

  static final RoleService _instance = RoleService._internal();

  static RoleService get instance => _instance;

  factory RoleService() => _instance;

  final SupabaseClient _client;
  final Map<String, String> _roles = <String, String>{};

  static const attendeeRole = 'attendee';
  static const hostRole = 'host';
  static const eventManagerRole = 'event_manager';
  static const adminRole = 'admin';
  static const superAdminRole = 'super_admin';

  static const supportedRoles = {
    attendeeRole,
    hostRole,
    eventManagerRole,
    adminRole,
    superAdminRole,
  };

  static String normalizeRole(Object? value) {
    final role = value?.toString().trim();
    return supportedRoles.contains(role) ? role! : attendeeRole;
  }

  String? cachedRole(String userId) => _roles[userId];

  Future<String> getRole(String userId) async {
    final cachedRole = _roles[userId];
    if (cachedRole != null) {
      return cachedRole;
    }

    try {
      final row = await _client
          .from('profiles')
          .select('role')
          .eq('id', userId)
          .maybeSingle();
      final role = normalizeRole(row?['role']);
      _roles[userId] = role;
      return role;
    } catch (_) {
      return attendeeRole;
    }
  }

  Future<void> refreshRole(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select('role')
          .eq('id', userId)
          .maybeSingle();
      _roles[userId] = normalizeRole(row?['role']);
    } catch (_) {
      _roles[userId] = attendeeRole;
    }
  }

  void setRole(String userId, String role) {
    _roles[userId] = role;
  }

  void clear() {
    _roles.clear();
  }

  Future<bool> isOrganizer(String userId) async {
    final role = await getRole(userId);
    return role == hostRole ||
        role == eventManagerRole ||
        role == adminRole ||
        role == superAdminRole;
  }

  Future<bool> isSuperAdmin(String userId) async {
    final role = await getRole(userId);
    return role == 'super_admin';
  }

  Future<bool> isActivePlatformAdmin(String userId) async {
    if (_client.auth.currentUser?.id != userId) return false;
    try {
      return await _client.rpc('is_active_platform_admin') == true;
    } catch (_) {
      return false;
    }
  }
}
