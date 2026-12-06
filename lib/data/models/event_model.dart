import 'package:freezed_annotation/freezed_annotation.dart';
import 'venue_model.dart';

part 'event_model.freezed.dart';
part 'event_model.g.dart';

/// Future Times event model populated from Supabase.
@freezed
class EventModel with _$EventModel {
  const factory EventModel({
    required String id,
    required EventText name,
    EventText? description,
    required String url,
    required EventDateTime start,
    required EventDateTime end,
    EventImage? logo,
    VenueModel? venue,
    String? categoryId,
    String? categoryLabel,
    String? subcategoryId,
    @Default(false) bool isFree,
    @Default(false) bool isOnlineEvent,
    int? capacity,
    @Default(0) int attendeeCount,
    @Default(false) bool featured,
    @Default([]) List<String> tags,
    @Default([]) List<String> lineup,
    String? organizerName,
    String? status,
    String? currency,
    @Default([]) List<TicketClass> ticketClasses,
  }) = _EventModel;

  factory EventModel.fromJson(Map<String, dynamic> json) =>
      _$EventModelFromJson(json);
}

// ─── Supporting Types ──────────────────────────────────────────────────────

@freezed
class EventText with _$EventText {
  const factory EventText({
    required String text,
    required String html,
  }) = _EventText;

  factory EventText.fromJson(Map<String, dynamic> json) =>
      _$EventTextFromJson(json);
}

@freezed
class EventDateTime with _$EventDateTime {
  const factory EventDateTime({
    required String timezone,
    required String utc,
    required String local,
  }) = _EventDateTime;

  factory EventDateTime.fromJson(Map<String, dynamic> json) =>
      _$EventDateTimeFromJson(json);

  /// Parse to [DateTime] in local timezone
  static DateTime toDateTime(EventDateTime dt) => DateTime.parse(dt.local);
}

@freezed
class EventImage with _$EventImage {
  const factory EventImage({
    required String id,
    String? url,
    EventImageDimensions? original,
    EventImageDimensions? crop,
  }) = _EventImage;

  factory EventImage.fromJson(Map<String, dynamic> json) =>
      _$EventImageFromJson(json);
}

@freezed
class EventImageDimensions with _$EventImageDimensions {
  const factory EventImageDimensions({
    required String url,
    int? width,
    int? height,
  }) = _EventImageDimensions;

  factory EventImageDimensions.fromJson(Map<String, dynamic> json) =>
      _$EventImageDimensionsFromJson(json);
}

@freezed
class TicketClass with _$TicketClass {
  const factory TicketClass({
    required String id,
    required String name,
    @Default(true) bool free,
    EventCost? cost,
    int? quantityTotal,
    int? quantitySold,
    String? salesStart,
    String? salesEnd,
    @Default(false) bool hidden,
  }) = _TicketClass;

  factory TicketClass.fromJson(Map<String, dynamic> json) =>
      _$TicketClassFromJson(json);
}

@freezed
class EventCost with _$EventCost {
  const factory EventCost({
    required String currency,
    required int value,
    required String display,
  }) = _EventCost;

  factory EventCost.fromJson(Map<String, dynamic> json) =>
      _$EventCostFromJson(json);
}

// ─── Convenience extension ───────────────────────────────────────────────────

/// Getters that can't live inside the freezed factory.
extension EventModelX on EventModel {
  /// URL-safe slug — currently just the Eventbrite ID.
  String get slug => id;

  /// Parsed start date/time in local timezone.
  DateTime get startsAt => EventDateTime.toDateTime(start);

  /// Alias for [startsAt] used in newer UI code.
  DateTime get date => startsAt;

  /// Customer-facing visibility rule shared by online and cached event lists.
  /// Events with no reliable end timestamp use the parser's documented
  /// four-hour fallback window.
  bool get isPubliclyActive {
    if (status != 'published' && status != 'sold_out') return false;
    return endDateTime.isAfter(DateTime.now());
  }

  DateTime get endDateTime => EventDateTime.toDateTime(end);
}
