import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/ft_service_booking.dart';
import '../../data/repositories/ft_services_repository.dart';

class MyHiresScreen extends StatefulWidget {
  const MyHiresScreen({super.key});
  @override
  State<MyHiresScreen> createState() => _MyHiresScreenState();
}

class _MyHiresScreenState extends State<MyHiresScreen> {
  late Future<List<FtServiceBooking>> _future;
  String _filter = 'All';
  @override
  void initState() {
    super.initState();
    _future = FtServicesRepository().myBookings();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('My hires')),
        body: FutureBuilder<List<FtServiceBooking>>(
          future: _future,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              if (snapshot.hasError)
                return Center(
                    child: Text(
                        'Hires unavailable: ' + snapshot.error.toString()));
              return const Center(child: CircularProgressIndicator());
            }
            final all = snapshot.data!;
            final bookings = _filter == 'All'
                ? all
                : all.where((item) => item.status == _filter).toList();
            return Column(children: [
              SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                      children: [
                    'All',
                    'draft',
                    'pending_review',
                    'approved',
                    'active',
                    'completed',
                    'cancelled'
                  ]
                          .map((value) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                  label: Text(value),
                                  selected: _filter == value,
                                  onSelected: (_) =>
                                      setState(() => _filter = value))))
                          .toList())),
              Expanded(
                  child: bookings.isEmpty
                      ? const Center(child: Text('No hires match this filter.'))
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: bookings.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, index) {
                            final booking = bookings[index];
                            return Card(
                                child: ListTile(
                              title:
                                  Text(booking.serviceName ?? 'Service hire'),
                              subtitle: Text(
                                  (booking.bookingReference ?? booking.id) +
                                      '\nQty ' +
                                      booking.quantity.toString()),
                              isThreeLine: true,
                              trailing: Chip(label: Text(booking.status)),
                              onTap: () =>
                                  context.push('/my-hires/' + booking.id),
                            ));
                          })),
            ]);
          },
        ),
      );
}
