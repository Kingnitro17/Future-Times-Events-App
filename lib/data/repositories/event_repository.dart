import 'dart:convert';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/app_failure.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/event_partner.dart';
import '../models/event_model.dart';
import '../models/event_list_response.dart';
import '../services/supabase_event_service.dart';
import '../services/offline_store.dart';

class EventRepository {
  EventRepository({
    SupabaseEventService? service,
    SupabaseClient? client,
    OfflineStore? offlineStore,
  })  : _service = service ?? SupabaseEventService(client: client),
        _client = client,
        _offlineStore = offlineStore ?? createOfflineStore();

  final SupabaseEventService _service;
  final SupabaseClient? _client;
  final OfflineStore _offlineStore;
  final Map<String, EventListResponse> _cache = {};
  final Map<String, Future<EventListResponse>> _inFlight = {};
  SupabaseClient get _supabaseClient => _client ?? Supabase.instance.client;

  Future<EventListResponse> getEvents({
    String? categoryId,
    String? query,
    String? locationAddress,
    double? locationLatitude,
    double? locationLongitude,
    String? startDateRangeStart,
    String? startDateRangeEnd,
    bool? isFree,
    int page = 1,
    bool forceRefresh = false,
  }) async {
    final key =
        '$categoryId|$query|$locationAddress|$startDateRangeStart|$startDateRangeEnd|$isFree|$page';
    final cached = _cache[key];
    if (!forceRefresh && cached != null) {
      return _activeResponse(cached);
    }
    if (!forceRefresh) {
      final pending = _inFlight[key];
      if (pending != null) return _activeResponse(await pending);
    }
    final request = _fetchAndCache(
      key: key,
      categoryId: categoryId,
      query: query,
      locationAddress: locationAddress,
      startDateRangeStart: startDateRangeStart,
      startDateRangeEnd: startDateRangeEnd,
      isFree: isFree,
      page: page,
    );
    _inFlight[key] = request;
    try {
      return await request;
    } catch (_) {
      final offline = await _readPersisted(key, page);
      if (offline != null) {
        final active = _activeResponse(offline);
        _cache[key] = active;
        return active;
      }
      rethrow;
    } finally {
      if (identical(_inFlight[key], request)) _inFlight.remove(key);
    }
  }

  Future<EventListResponse> _fetchAndCache({
    required String key,
    String? categoryId,
    String? query,
    String? locationAddress,
    String? startDateRangeStart,
    String? startDateRangeEnd,
    bool? isFree,
    required int page,
  }) async {
    final response = await _service
        .fetchEvents(
          category: categoryId,
          query: query,
          city: locationAddress,
          startDate: startDateRangeStart,
          endDate: startDateRangeEnd,
          isFree: isFree,
          page: page,
        )
        .timeout(const Duration(seconds: 15));
    _cache[key] = response;
    await _persist(key, response);
    return response;
  }

  Future<EventModel> getEventById(String eventId) =>
      _service.fetchEventById(eventId);

  Future<({EventModel event, List<EventPartner> partners, bool hasFtPartner})>
      getEventWithPartners(String eventId) async {
    try {
      final row = await _supabaseClient
          .from('events')
          .select(SupabaseEventService.selection)
          .eq('id', eventId)
          .single();
      final partnerRows = await _supabaseClient
          .from('event_partners')
          .select()
          .eq('event_id', eventId)
          .order('sort_order')
          .order('name');
      final hasFtPartner = await _supabaseClient.rpc(
        'event_has_ft_service',
        params: {'p_event_id': eventId},
      );
      return (
        event: eventFromSupabaseRow(row),
        partners: partnerRows
            .map<EventPartner>((item) => EventPartner.fromSupabase(item))
            .toList(growable: false),
        hasFtPartner: hasFtPartner == true,
      );
    } on PostgrestException catch (error) {
      throw DataFailure(
        'Event partners could not be loaded.',
        code: error.code,
        cause: error,
      );
    }
  }

  Future<List<EventModel>> getEventsByIds(Iterable<String> eventIds) =>
      _service.fetchEventsByIds(eventIds);

  EventListResponse _activeResponse(EventListResponse response) {
    final active = response.events
        .where((event) => event.isPubliclyActive)
        .toList(growable: false);
    return EventListResponse(
      events: active,
      pagination: PaginationMeta(
        objectCount: active.length,
        pageNumber: response.pagination.pageNumber,
        pageSize: response.pagination.pageSize,
        pageCount: response.pagination.pageCount,
        hasMoreItems: response.pagination.hasMoreItems,
      ),
    );
  }

  Future<Map<String, int>> getStartingPrices(Iterable<String> eventIds) async {
    final ids = eventIds.toSet().toList(growable: false);
    if (ids.isEmpty) return const {};
    final rows = await _supabaseClient
        .from('events')
        .select('id,price')
        .inFilter('id', ids)
        .eq('status', 'published');
    final prices = <String, int>{};
    for (final row in rows) {
      final price = double.tryParse(row['price']?.toString() ?? '');
      if (price != null && price.isFinite && price >= 0) {
        prices[row['id'].toString()] = (price * 100).round();
      }
    }
    return prices;
  }

  Future<List<EventModel>> getNearbyEvents({
    required double latitude,
    required double longitude,
    double radiusKm = 50,
    int limit = 50,
  }) async {
    if (!_validEventCoordinate(latitude, longitude) ||
        !radiusKm.isFinite ||
        radiusKm < 0 ||
        limit <= 0) {
      return const [];
    }
    final events = await _fetchPublishedEvents();
    const distance = Distance();
    final origin = LatLng(latitude, longitude);
    final nearby = events.where((event) {
      final point = _pointForEvent(event);
      return event.isPubliclyActive &&
          point != null &&
          distance.as(LengthUnit.Kilometer, origin, point) <= radiusKm;
    }).toList()
      ..sort((a, b) =>
          distance.as(LengthUnit.Meter, origin, _pointForEvent(a)!).compareTo(
                distance.as(LengthUnit.Meter, origin, _pointForEvent(b)!),
              ));
    return nearby.take(limit).toList();
  }

  Future<List<EventModel>> getEventsWithinBounds({
    required double northEastLat,
    required double northEastLng,
    required double southWestLat,
    required double southWestLng,
    int limit = 100,
  }) async {
    if (!_validGeoCoordinate(northEastLat, northEastLng) ||
        !_validGeoCoordinate(southWestLat, southWestLng) ||
        northEastLat < southWestLat ||
        limit <= 0) {
      return const [];
    }

    final events = await _fetchPublishedEvents();
    final bounded = events.where((event) {
      if (!event.isPubliclyActive) return false;
      final point = _pointForEvent(event);
      if (point == null ||
          point.latitude < southWestLat ||
          point.latitude > northEastLat) {
        return false;
      }
      if (southWestLng <= northEastLng) {
        return point.longitude >= southWestLng &&
            point.longitude <= northEastLng;
      }
      return point.longitude >= southWestLng || point.longitude <= northEastLng;
    }).toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return bounded.take(limit).toList(growable: false);
  }

  Future<List<EventModel>> _fetchPublishedEvents() async {
    final events = <EventModel>[];
    var page = 1;
    while (true) {
      final response = await _service.fetchEvents(page: page);
      events.addAll(response.events);
      if (!response.pagination.hasMoreItems) break;
      page++;
    }
    return events;
  }

  Future<List<TicketClass>> getTicketClasses(String eventId) async =>
      (await _service.fetchEventById(eventId)).ticketClasses;

  void clearCache() => _cache.clear();

  static String _storageKey(String key) =>
      'future_times.events.${base64Url.encode(utf8.encode(key))}';

  Future<void> _persist(String key, EventListResponse response) async {
    final payload = jsonEncode({
      'saved_at': DateTime.now().toUtc().toIso8601String(),
      'events': response.events.map((event) => event.toJson()).toList(),
      'has_more': response.pagination.hasMoreItems,
    });
    await _offlineStore.put(
      namespace: 'events',
      key: key,
      payload: payload,
    );
  }

  LatLng? _pointForEvent(EventModel event) {
    final lat = double.tryParse(event.venue?.latitude ?? '');
    final lng = double.tryParse(event.venue?.longitude ?? '');
    if (lat == null || lng == null || !_validEventCoordinate(lat, lng)) {
      return null;
    }
    return LatLng(lat, lng);
  }

  static bool _validGeoCoordinate(double latitude, double longitude) =>
      latitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude.isFinite &&
      longitude >= -180 &&
      longitude <= 180;

  static bool _validEventCoordinate(double latitude, double longitude) =>
      _validGeoCoordinate(latitude, longitude) &&
      !(latitude == 0 && longitude == 0);

  Future<EventListResponse?> _readPersisted(String key, int page) async {
    try {
      var raw = await _offlineStore.get(namespace: 'events', key: key);
      // One-time migration from the previous SharedPreferences cache.
      if (raw == null) {
        final preferences = await SharedPreferences.getInstance();
        raw = preferences.getString(_storageKey(key));
        if (raw != null) {
          await _offlineStore.put(
            namespace: 'events',
            key: key,
            payload: raw,
          );
          await preferences.remove(_storageKey(key));
        }
      }
      if (raw == null) return null;
      final payload = jsonDecode(raw) as Map<String, dynamic>;
      if (DateTime.tryParse(payload['saved_at']?.toString() ?? '') == null) {
        return null;
      }
      final rows = payload['events'] as List<dynamic>?;
      if (rows == null) return null;
      final events = rows
          .map((row) => EventModel.fromJson(row as Map<String, dynamic>))
          .toList();
      return EventListResponse(
        events: events,
        pagination: PaginationMeta(
          objectCount: events.length,
          pageNumber: page,
          pageSize: events.length,
          pageCount: page,
          hasMoreItems: payload['has_more'] == true,
        ),
      );
    } catch (_) {
      return null;
    }
  }
}
