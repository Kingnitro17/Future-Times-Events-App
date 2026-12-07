class FutureTogetherInvitation {
  const FutureTogetherInvitation({
    required this.id,
    required this.eventId,
    required this.creatorId,
    required this.invitationType,
    required this.message,
    required this.capacity,
    required this.expiresAt,
    required this.status,
    this.ticketsCovered = false,
    this.foodCovered = false,
    this.transportCovered = false,
  });

  final String id;
  final String eventId;
  final String creatorId;
  final String invitationType;
  final String message;
  final int capacity;
  final DateTime expiresAt;
  final String status;
  final bool ticketsCovered;
  final bool foodCovered;
  final bool transportCovered;

  factory FutureTogetherInvitation.fromJson(Map<String, dynamic> json) =>
      FutureTogetherInvitation(
        id: json['id'].toString(),
        eventId: json['event_id'].toString(),
        creatorId: json['creator_id'].toString(),
        invitationType: json['invitation_type']?.toString() ?? 'buddy',
        message: json['message']?.toString() ?? '',
        capacity: int.tryParse('${json['capacity']}') ?? 1,
        expiresAt: DateTime.parse(json['expires_at'].toString()),
        status: json['status']?.toString() ?? 'open',
        ticketsCovered: json['tickets_covered'] == true,
        foodCovered: json['food_covered'] == true,
        transportCovered: json['transport_covered'] == true,
      );
}
