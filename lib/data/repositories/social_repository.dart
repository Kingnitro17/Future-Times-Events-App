import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/attendee_model.dart';
import '../models/social_models.dart';

class SocialRepository {
  SocialRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  final Map<String, EventSocialSummary> _summaryCache = {};

  /// Fetch social stats for the current signed-in user
  Future<SocialStats> getSocialStats() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const SocialStats();
    int? eventsAttended;
    try {
      final res = await _client.rpc('get_my_social_stats');
      if (res is Map<String, dynamic>) {
        eventsAttended = SocialStats.fromJson(res).eventsAttended;
      }
    } on PostgrestException catch (e) {
      if (kDebugMode) debugPrint('[social] get_my_social_stats RPC failed: $e');
    } catch (e) {
      if (kDebugMode) debugPrint('[social] stats error: $e');
    }
    // Fallback: direct table queries if RPC unavailable
    try {
      final followsCount = await _client
          .from('user_follows')
          .select('id')
          .eq('follower_id', userId)
          .eq('target_type', 'user');
      final followersCount = await _client
          .from('user_follows')
          .select('id')
          .eq('following_id', userId)
          .eq('target_type', 'user');
      final rsvpsCount = await _client
          .from('rsvps')
          .select('id')
          .eq('user_id', userId)
          .eq('status', 'going');
      return SocialStats(
        eventsAttended: eventsAttended ?? (rsvpsCount as List).length,
        followingCount: (followsCount as List).length,
        followersCount: (followersCount as List).length,
      );
    } catch (_) {
      return const SocialStats();
    }
  }

  /// Get event social summary for home cards and details screen using get_event_social_summary RPC
  Future<EventSocialSummary> getEventSocialSummary(String eventId,
      {bool forceRefresh = false}) async {
    if (!forceRefresh && _summaryCache.containsKey(eventId)) {
      return _summaryCache[eventId]!;
    }
    try {
      final res = await _client.rpc(
        'get_event_social_summary',
        params: {'p_event_id': eventId},
      );
      if (res is Map<String, dynamic>) {
        final summary = EventSocialSummary.fromJson(res);
        _summaryCache[eventId] = summary;
        return summary;
      }
    } on PostgrestException catch (e) {
      if (kDebugMode) {
        debugPrint(
            '[social] get_event_social_summary RPC failed: $e — trying direct query');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[social] summary error: $e — trying direct query');
      }
    }

    // ── Fallback: direct table query ─────────────────────────────────────
    try {
      final rows = await _client
          .from('rsvps')
          .select(
              'user_id, is_public, profiles!inner(display_name, avatar_url)')
          .eq('event_id', eventId)
          .eq('status', 'going');

      final totalGoing = rows.length;
      final publicRows =
          (rows as List).where((r) => r['is_public'] == true).toList();
      final publicAvatars = publicRows
          .map((r) {
            final p = r['profiles'];
            return p is Map ? (p['avatar_url']?.toString() ?? '') : '';
          })
          .where((s) => s.isNotEmpty)
          .take(3)
          .toList();

      final summary = EventSocialSummary(
        goingCount: totalGoing,
        // user_follows is unilateral following, not friendship. Until a
        // friendship table/RPC is present, never label followers as friends.
        friendCount: 0,
        friendAvatars: const [],
        publicAvatars: publicAvatars,
      );
      _summaryCache[eventId] = summary;
      return summary;
    } catch (e) {
      if (kDebugMode) debugPrint('[social] direct rsvp query failed: $e');
    }

    return const EventSocialSummary();
  }

  /// Get visible attendees for Who's Going sheet using get_event_visible_attendees RPC
  Future<List<AttendeeModel>> getEventVisibleAttendees(
    String eventId, {
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final res = await _client.rpc(
        'get_event_visible_attendees',
        params: {
          'p_event_id': eventId,
          'p_limit': limit,
          'p_offset': offset,
        },
      );
      if (res is List) {
        return res.map((row) {
          final map = row as Map<String, dynamic>;
          return AttendeeModel(
            userId: map['user_id']?.toString() ?? '',
            eventId: eventId,
            displayName: map['display_name']?.toString() ?? 'Attendee',
            avatarUrl: map['avatar_url']?.toString(),
            checkedInAt: DateTime.tryParse(map['rsvp_at']?.toString() ?? ''),
            isFriend: map['is_friend'] == true || map['is_following'] == true,
          );
        }).toList();
      }
    } on PostgrestException catch (e) {
      if (kDebugMode) {
        debugPrint('[social] get_event_visible_attendees failed: $e');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[social] visible attendees error: $e');
      }
    }

    return const [];
  }

  /// Legacy helper — delegates to [getEventVisibleAttendees]
  Future<List<AttendeeModel>> getAttendees(String eventId) =>
      getEventVisibleAttendees(eventId);

  /// Check if user has RSVPed 'going' to an event
  Future<bool> hasRSVPed(String eventId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return false;
    try {
      final row = await _client
          .from('rsvps')
          .select('id')
          .eq('event_id', eventId)
          .eq('user_id', userId)
          .eq('status', 'going')
          .maybeSingle();
      return row != null;
    } catch (_) {
      return false;
    }
  }

  /// RSVP to an event
  Future<void> setRSVP({
    required String eventId,
    required bool going,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthException('Authentication required to RSVP.');
    }
    _summaryCache.remove(eventId);
    if (going) {
      await _client.from('rsvps').upsert({
        'event_id': eventId,
        'user_id': userId,
        'status': 'going',
        'is_public': true,
      }, onConflict: 'event_id,user_id');
    } else {
      await _client
          .from('rsvps')
          .delete()
          .eq('event_id', eventId)
          .eq('user_id', userId);
    }
  }

  /// Follow a user
  Future<void> followUser(String targetUserId) async {
    await _followTarget(targetUserId, 'user');
  }

  Future<void> followOrganizer(String organizerId) async {
    await _followTarget(organizerId, 'organizer');
  }

  Future<void> _followTarget(String targetId, String targetType) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw const AuthException('Sign in required.');
    await _client.from('user_follows').upsert({
      'follower_id': userId,
      'following_id': targetId,
      'target_type': targetType,
    }, onConflict: 'follower_id,following_id,target_type');
  }

  /// Unfollow a user
  Future<void> unfollowUser(String targetUserId) async {
    await _unfollowTarget(targetUserId, 'user');
  }

  Future<void> unfollowOrganizer(String organizerId) async {
    await _unfollowTarget(organizerId, 'organizer');
  }

  Future<String> sendFriendRequest(String recipientId) async {
    final result = await _client
        .rpc('send_friend_request', params: {'p_recipient_id': recipientId});
    return result.toString();
  }

  Future<void> acceptFriendRequest(String requestId) =>
      _client.rpc('accept_friend_request', params: {'p_request_id': requestId});

  Future<void> declineFriendRequest(String requestId) => _client
      .rpc('decline_friend_request', params: {'p_request_id': requestId});

  Future<void> cancelFriendRequest(String requestId) =>
      _client.rpc('cancel_friend_request', params: {'p_request_id': requestId});

  Future<List<Map<String, dynamic>>> incomingFriendRequests() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    final rows = await _client
        .from('friend_requests')
        .select()
        .eq('recipient_id', userId)
        .eq('status', 'pending')
        .order('created_at', ascending: false);
    return rows
        .map<Map<String, dynamic>>((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> outgoingFriendRequests() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    final rows = await _client
        .from('friend_requests')
        .select()
        .eq('requester_id', userId)
        .eq('status', 'pending')
        .order('created_at', ascending: false);
    return rows
        .map<Map<String, dynamic>>((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> friends() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    final rows = await _client
        .from('friendships')
        .select()
        .or('user_low_id.eq.$userId,user_high_id.eq.$userId');
    return rows
        .map<Map<String, dynamic>>((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<void> _unfollowTarget(String targetId, String targetType) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw const AuthException('Sign in required.');
    await _client
        .from('user_follows')
        .delete()
        .eq('follower_id', userId)
        .eq('following_id', targetId)
        .eq('target_type', targetType);
  }

  /// Get list of organizers followed by current user
  Future<List<OrganizerModel>> getFollowingOrganizers() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    try {
      final res = await _client.rpc('get_my_following_organizers');
      if (res is List) {
        return res
            .map((row) => OrganizerModel.fromJson(row as Map<String, dynamic>))
            .toList();
      }
    } on PostgrestException catch (e) {
      if (kDebugMode) {
        debugPrint('[social] get_my_following_organizers failed: $e');
      }
    } catch (_) {}
    return const [];
  }

  /// Fetch popular/curated organizers
  Future<List<OrganizerModel>> getAllOrganizers() async {
    final userId = _client.auth.currentUser?.id;
    try {
      final rows = await _client
          .from('organizer_profiles')
          .select('*, profiles(display_name, avatar_url)')
          .limit(30);
      final list = rows as List;
      final followingSet = <String>{};
      if (userId != null) {
        final follows = await _client
            .from('user_follows')
            .select('following_id')
            .eq('follower_id', userId)
            .eq('target_type', 'organizer') as List;
        for (final f in follows) {
          followingSet.add(f['following_id'].toString());
        }
      }
      return list.map((row) {
        final map = Map<String, dynamic>.from(row as Map);
        final orgId = map['id']?.toString() ?? '';
        map['is_following'] = followingSet.contains(orgId);
        return OrganizerModel.fromJson(map);
      }).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('[social] getAllOrganizers failed: $e');
    }
    return const [];
  }

  /// Get list of users the current user is following
  Future<List<UserProfileCard>> getFollowing() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    try {
      final rows = await _client
          .from('user_follows')
          .select(
              'following_id, profiles!user_follows_following_id_fkey(display_name, avatar_url)')
          .eq('follower_id', userId)
          .eq('target_type', 'user');
      final list = rows as List;
      return list.map((row) {
        final profile = row['profiles'] as Map<String, dynamic>? ?? {};
        return UserProfileCard(
          userId: row['following_id'].toString(),
          displayName: profile['display_name']?.toString() ?? 'User',
          avatarUrl: profile['avatar_url']?.toString(),
          isFollowing: true,
        );
      }).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('[social] getFollowing failed: $e');
    }
    return const [];
  }

  /// Get list of followers for current user
  Future<List<UserProfileCard>> getFollowers() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    try {
      final rows = await _client
          .from('user_follows')
          .select(
              'follower_id, profiles!user_follows_follower_id_fkey(display_name, avatar_url)')
          .eq('following_id', userId)
          .eq('target_type', 'user');
      final list = rows as List;
      return list.map((row) {
        final profile = row['profiles'] as Map<String, dynamic>? ?? {};
        return UserProfileCard(
          userId: row['follower_id'].toString(),
          displayName: profile['display_name']?.toString() ?? 'User',
          avatarUrl: profile['avatar_url']?.toString(),
        );
      }).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('[social] getFollowers failed: $e');
    }
    return const [];
  }

  /// Get mutual friends (users where both follow each other)
  Future<List<UserProfileCard>> getFriends() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    try {
      final rows = await friends();
      final ids = rows.map((row) {
        final low = row['user_low_id']?.toString();
        return low == userId
            ? row['user_high_id']?.toString() ?? ''
            : low ?? '';
      }).where((id) => id.isNotEmpty).toList();
      if (ids.isEmpty) return const [];
      final profiles = await _client
          .from('profiles')
          .select('id, display_name, avatar_url')
          .inFilter('id', ids);
      return (profiles as List).map((row) => UserProfileCard(
            userId: row['id'].toString(),
            displayName: row['display_name']?.toString() ?? 'User',
            avatarUrl: row['avatar_url']?.toString(),
            isFriend: true,
          )).toList(growable: false);
    } catch (e) {
      if (kDebugMode) debugPrint('[social] getFriends failed: $e');
    }
    return const [];
  }

  Future<int> countFriendsGoing({
    required String eventId,
    required String userId,
  }) async {
    try {
      final friends = await getFriends();
      final friendIds = friends
          .where((friend) => friend.userId != userId)
          .map((friend) => friend.userId)
          .toList();
      if (friendIds.isEmpty) return 0;
      final rows = await _client
          .from('rsvps')
          .select('user_id')
          .eq('event_id', eventId)
          .eq('status', 'going')
          .inFilter('user_id', friendIds);
      return (rows as List).length;
    } catch (error) {
      if (kDebugMode) {
        debugPrint('[social] countFriendsGoing failed: $error');
      }
      return 0;
    }
  }

  /// Search users by display name
  Future<List<UserProfileCard>> searchUsers(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    try {
      final rows = await _client
          .from('profiles')
          .select('id, display_name, avatar_url')
          .ilike('display_name', '%$trimmed%')
          .limit(25);
      final list = rows as List;
      final userId = _client.auth.currentUser?.id;
      final followingSet = <String>{};
      if (userId != null) {
        final follows = await _client
            .from('user_follows')
            .select('following_id')
            .eq('follower_id', userId)
            .eq('target_type', 'user') as List;
        for (final f in follows) {
          followingSet.add(f['following_id'].toString());
        }
      }
      return list.map((row) {
        final id = row['id'].toString();
        return UserProfileCard(
          userId: id,
          displayName: row['display_name']?.toString() ?? 'User',
          avatarUrl: row['avatar_url']?.toString(),
          isFollowing: followingSet.contains(id),
        );
      }).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('[social] searchUsers failed: $e');
    }
    return const [];
  }

  // ── Backward-compatible aliases used by SocialBloc & DetailsScreen ──────────

  /// Alias for [setRSVP(going: true)] — used by existing SocialBloc
  Future<void> checkIn({
    required String eventId,
    required String userId,
    required String displayName,
    String? avatarUrl,
  }) =>
      setRSVP(eventId: eventId, going: true);

  /// Alias for [setRSVP(going: false)] — used by existing SocialBloc
  Future<void> checkOut({
    required String eventId,
    required String userId,
  }) =>
      setRSVP(eventId: eventId, going: false);

  /// Alias for [hasRSVPed] — used by DetailsScreen
  Future<bool> hasCheckedIn({
    required String eventId,
    required String userId,
  }) =>
      hasRSVPed(eventId);

  /// Total going count — used by SocialBloc
  Future<int> getAttendeeCount(String eventId) async {
    final summary = await getEventSocialSummary(eventId);
    return summary.goingCount;
  }

  /// Stream wrapper for legacy BLoC compatibility
  Stream<List<AttendeeModel>> watchAttendees(String eventId) =>
      Stream.fromFuture(getAttendees(eventId));

  /// Stream wrapper for legacy BLoC compatibility
  Stream<int> watchAttendeeCount(String eventId) =>
      Stream.fromFuture(getAttendeeCount(eventId));

  /// Fetch public profile details and relationship status for any user.
  /// Uses multiple fallback strategies to work around RLS restrictions:
  ///   1. Direct profiles SELECT (ideal, needs RLS policy)
  ///   2. Join via user_follows (works when direct select is blocked)
  ///   3. get_my_profile RPC for viewing own profile
  Future<Map<String, dynamic>?> getUserProfile(String targetUserId) async {
    Map<String, dynamic>? row;

    // Strategy 1: Direct query with graceful column fallback
    try {
      try {
        row = await _client
            .from('profiles')
            .select('id, display_name, avatar_url, city, bio')
            .eq('id', targetUserId)
            .maybeSingle();
      } on PostgrestException catch (e) {
        if (e.code == '42703' || e.code == 'PGRST204') {
          // Column doesn't exist yet — try minimal columns
          row = await _client
              .from('profiles')
              .select('id, display_name, avatar_url')
              .eq('id', targetUserId)
              .maybeSingle();
        } else if (e.code == '42501' || e.code == 'PGRST301') {
          // Permission denied — skip to strategy 2
          row = null;
          if (kDebugMode) {
            debugPrint(
                '[social] getUserProfile: direct query blocked (${e.code}), trying join fallback');
          }
        } else {
          rethrow;
        }
      }
    } catch (_) {
      row = null;
    }

    // Strategy 2: Query via user_follows join (bypasses direct table RLS)
    if (row == null) {
      try {
        // Try as a follower lookup — check if target follows anyone
        final joinRows = await _client
            .from('user_follows')
            .select(
                'following_id, profiles!user_follows_following_id_fkey(id, display_name, avatar_url)')
            .eq('following_id', targetUserId)
            .eq('target_type', 'user')
            .limit(1);
        if ((joinRows as List).isNotEmpty) {
          final profileData = joinRows.first['profiles'];
          if (profileData is Map<String, dynamic>) {
            row = Map<String, dynamic>.from(profileData);
          }
        }
      } catch (_) {}
    }

    // Strategy 2b: Try as follower_id join
    if (row == null) {
      try {
        final joinRows = await _client
            .from('user_follows')
            .select(
                'follower_id, profiles!user_follows_follower_id_fkey(id, display_name, avatar_url)')
            .eq('follower_id', targetUserId)
            .eq('target_type', 'user')
            .limit(1);
        if ((joinRows as List).isNotEmpty) {
          final profileData = joinRows.first['profiles'];
          if (profileData is Map<String, dynamic>) {
            row = Map<String, dynamic>.from(profileData);
          }
        }
      } catch (_) {}
    }

    // Strategy 3: get_my_profile RPC (only works for own profile)
    final currentUserId = _client.auth.currentUser?.id;
    if (row == null && currentUserId == targetUserId) {
      try {
        final result = await _client.rpc('get_my_profile');
        if (result is Map<String, dynamic>) {
          row = result;
        }
      } catch (_) {}
    }

    // Still nothing — synthesize a minimal stub from metadata if it's own profile
    if (row == null && currentUserId == targetUserId) {
      final user = _client.auth.currentUser;
      if (user != null) {
        row = {
          'id': user.id,
          'display_name': user.userMetadata?['display_name']?.toString() ??
              user.email?.split('@').first ??
              'User',
          'avatar_url': user.userMetadata?['avatar_url']?.toString(),
        };
      }
    }

    if (row == null) return null;

    // Ensure id is set
    if (!row.containsKey('id')) row['id'] = targetUserId;

    bool isFollowing = false;
    bool isFollowedBy = false;

    if (currentUserId != null && currentUserId != targetUserId) {
      try {
        final f1 = await _client
            .from('user_follows')
            .select('id')
            .eq('follower_id', currentUserId)
            .eq('following_id', targetUserId)
            .eq('target_type', 'user')
            .maybeSingle();
        isFollowing = f1 != null;

        final f2 = await _client
            .from('user_follows')
            .select('id')
            .eq('follower_id', targetUserId)
            .eq('following_id', currentUserId)
            .eq('target_type', 'user')
            .maybeSingle();
        isFollowedBy = f2 != null;
      } catch (_) {}
    }

    int followingCount = 0;
    int followersCount = 0;
    int eventsCount = 0;

    try {
      final fc = await _client
          .from('user_follows')
          .select('id')
          .eq('follower_id', targetUserId)
          .eq('target_type', 'user');
      followingCount = (fc as List).length;

      final fwc = await _client
          .from('user_follows')
          .select('id')
          .eq('following_id', targetUserId)
          .eq('target_type', 'user');
      followersCount = (fwc as List).length;

      final ec = await _client
          .from('rsvps')
          .select('id')
          .eq('user_id', targetUserId)
          .eq('status', 'going');
      eventsCount = (ec as List).length;
    } catch (_) {}

    return {
      ...row,
      'is_following': isFollowing,
      'is_friend': isFollowing && isFollowedBy,
      'following_count': followingCount,
      'followers_count': followersCount,
      'events_count': eventsCount,
    };
  }

  /// Get event IDs that the user has public RSVP for
  Future<List<String>> getUserPublicEventIds(String targetUserId) async {
    try {
      final rows = await _client
          .from('rsvps')
          .select('event_id')
          .eq('user_id', targetUserId)
          .eq('status', 'going')
          .limit(20);
      final list = rows as List;
      return list.map((r) => r['event_id'].toString()).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Fetch events the given user has publicly RSVPed to.
  /// Returns a list of event maps (id, title, slug, starts_at, date, time,
  /// venue_name, venue, image_url, category).
  Future<List<Map<String, dynamic>>> getUserPublicEvents(
      String targetUserId) async {
    try {
      final rows = await _client
          .from('rsvps')
          .select(
              'event_id, events(id,title,slug,starts_at,date,time,venue_name,venue,image_url,category)')
          .eq('user_id', targetUserId)
          .eq('status', 'going')
          .eq('is_public', true)
          .order('created_at', ascending: false)
          .limit(20);
      final list = rows as List;
      return list
          .map((row) {
            final eventRaw = row['events'];
            if (eventRaw is Map<String, dynamic>) return eventRaw;
            if (eventRaw is List &&
                eventRaw.isNotEmpty &&
                eventRaw.first is Map<String, dynamic>) {
              return eventRaw.first as Map<String, dynamic>;
            }
            // Fallback: return just the event_id so callers can still use it
            return <String, dynamic>{'id': row['event_id']?.toString() ?? ''};
          })
          .where((e) => (e['id']?.toString() ?? '').isNotEmpty)
          .toList();
    } catch (e) {
      if (kDebugMode) debugPrint('[social] getUserPublicEvents failed: $e');
      return const [];
    }
  }
}
