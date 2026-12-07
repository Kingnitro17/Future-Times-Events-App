import '../../data/models/social_models.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/ft_services_repository.dart';
import '../../data/repositories/service_quotation_repository.dart';
import '../roles/role_service.dart';

class NotificationDestinationResolver {
  NotificationDestinationResolver({
    required this.authRepository,
    FtServicesRepository? bookings,
    ServiceQuotationRepository? quotations,
    RoleService? roles,
  })  : bookings = bookings ?? FtServicesRepository(),
        quotations = quotations ?? ServiceQuotationRepository(),
        roles = roles ?? RoleService.instance;

  final AuthRepository authRepository;
  final FtServicesRepository bookings;
  final ServiceQuotationRepository quotations;
  final RoleService roles;

  Future<String?> resolve(NotificationModel notification) async {
    final userId = authRepository.user?.id;
    if (userId == null) return null;
    if (notification.entityType == 'ft_service_booking') {
      final bookingId = notification.entityId;
      if (bookingId == null || bookingId.isEmpty) return null;
      final booking = await bookings.getBooking(bookingId);
      if (booking == null) return null;
      final isAdmin = await roles.isActivePlatformAdmin(userId);
      return NotificationDestinationPolicy.serviceBooking(
        bookingId: bookingId,
        isCustomer:
            booking.customerId == userId || booking.organizerId == userId,
        isAdmin: isAdmin,
      );
    }
    if (notification.entityType == 'friend_request') return '/network';
    if (notification.entityType == 'future_together_invitation' ||
        notification.entityType == 'future_together_response') {
      return '/future-together';
    }
    if (notification.entityType == 'future_together_conversation') {
      return '/future-together/conversations';
    }
    if (notification.entityType == 'service_quotation') {
      final quotationId = notification.entityId;
      if (quotationId == null || quotationId.isEmpty) return null;
      final quotation = await quotations.getById(quotationId);
      if (quotation == null) return null;
      final booking = await bookings.getBooking(quotation.bookingId);
      if (booking == null) return null;
      if (booking.customerId == userId) return '/quotations/$quotationId';
      if (await roles.isActivePlatformAdmin(userId)) {
        return '/admin/hires/${quotation.bookingId}';
      }
      return null;
    }
    if (notification.eventId != null && notification.eventId!.isNotEmpty) {
      return '/event/${Uri.encodeComponent(notification.eventId!)}';
    }
    final route = notification.payload['route']?.toString();
    return route != null && route.startsWith('/') && !route.startsWith('//')
        ? route
        : null;
  }
}

class NotificationDestinationPolicy {
  static String? serviceBooking({
    required String bookingId,
    required bool isCustomer,
    required bool isAdmin,
  }) {
    if (isCustomer) return '/my-hires/$bookingId';
    if (isAdmin) return '/admin/hires/$bookingId';
    return null;
  }
}
