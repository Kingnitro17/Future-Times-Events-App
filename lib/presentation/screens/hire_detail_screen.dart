import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/ft_service_booking.dart';
import '../../data/repositories/ft_services_repository.dart';
import '../../data/repositories/service_quotation_repository.dart';

class HireDetailScreen extends StatelessWidget {
  const HireDetailScreen({super.key, required this.bookingId});
  final String bookingId;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Hire details')),
        body: FutureBuilder<FtServiceBooking?>(
          future: FtServicesRepository().getBooking(bookingId),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              if (snapshot.hasError)
                return Center(
                    child: Text(
                        'Booking unavailable: ' + snapshot.error.toString()));
              return const Center(child: CircularProgressIndicator());
            }
            final booking = snapshot.data;
            if (booking == null)
              return const Center(child: Text('This hire is unavailable.'));
            return ListView(padding: const EdgeInsets.all(20), children: [
              Text(booking.serviceName ?? 'Service hire',
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(booking.bookingReference ?? booking.id,
                  style: const TextStyle(
                      color: AppColors.purple, fontWeight: FontWeight.w700)),
              const SizedBox(height: 20),
              _row('Status', booking.status),
              _row('Quantity', booking.quantity.toString()),
              _row(
                  'Hire period',
                  booking.startTime.toLocal().toString() +
                      ' – ' +
                      booking.endTime.toLocal().toString()),
              _row(
                  'Price',
                  booking.currency +
                      ' ' +
                      booking.totalPrice.toStringAsFixed(2)),
              _row(
                  'Deposit',
                  booking.currency +
                      ' ' +
                      booking.depositAmount.toStringAsFixed(2)),
              if (booking.eventId.isNotEmpty)
                _row('Event', booking.eventTitle ?? booking.eventId),
              if (booking.notes != null && booking.notes!.isNotEmpty)
                _row('Requirements', booking.notes!),
              FutureBuilder(
                future:
                    ServiceQuotationRepository().latestForBooking(booking.id),
                builder: (context, quotationSnapshot) {
                  final quotation = quotationSnapshot.data;
                  if (quotation == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          context.push('/quotations/${quotation.id}'),
                      icon: const Icon(Icons.request_quote_outlined),
                      label: Text('View quotation ${quotation.reference}'),
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
              const Text(
                  'Historical activity is shown only when persisted audit events are available.',
                  style: TextStyle(color: AppColors.textMuted)),
            ]);
          },
        ),
      );
  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 105,
              child: Text(label,
                  style: const TextStyle(fontWeight: FontWeight.w700))),
          Expanded(child: Text(value)),
        ]),
      );
}
