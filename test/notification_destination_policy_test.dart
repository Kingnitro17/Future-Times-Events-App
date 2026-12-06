import 'package:flutter_test/flutter_test.dart';
import 'package:future_times_events/services/notifications/notification_destination_resolver.dart';

void main() {
  test('customer-owned booking routes to the customer hire view', () {
    expect(
      NotificationDestinationPolicy.serviceBooking(
          bookingId: 'booking-1', isCustomer: true, isAdmin: false),
      '/my-hires/booking-1',
    );
  });

  test('admin-only booking routes to admin operations', () {
    expect(
      NotificationDestinationPolicy.serviceBooking(
          bookingId: 'booking-1', isCustomer: false, isAdmin: true),
      '/admin/hires/booking-1',
    );
  });

  test('an admin acting as a customer remains in the customer view', () {
    expect(
      NotificationDestinationPolicy.serviceBooking(
          bookingId: 'booking-1', isCustomer: true, isAdmin: true),
      '/my-hires/booking-1',
    );
  });

  test('inaccessible booking has no destination', () {
    expect(
      NotificationDestinationPolicy.serviceBooking(
          bookingId: 'booking-1', isCustomer: false, isAdmin: false),
      isNull,
    );
  });
}
