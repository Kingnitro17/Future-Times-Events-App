import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/ft_service.dart';
import '../../data/repositories/ft_services_repository.dart';

class HireRequestScreen extends StatefulWidget {
  const HireRequestScreen({super.key, required this.serviceId});
  final String serviceId;
  @override
  State<HireRequestScreen> createState() => _HireRequestScreenState();
}

class _HireRequestScreenState extends State<HireRequestScreen> {
  final _notes = TextEditingController();
  late Future<FtService?> _service;
  DateTime _start = DateTime.now().add(const Duration(days: 1));
  DateTime _end = DateTime.now().add(const Duration(days: 2));
  int _quantity = 1;
  bool _submitting = false;
  @override
  void initState() {
    super.initState();
    _service = FtServicesRepository().getService(widget.serviceId);
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit(FtService service) async {
    if (!_end.isAfter(_start)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Choose an end date after the start date.')));
      return;
    }
    setState(() => _submitting = true);
    try {
      final key = 'hire:' +
          service.id +
          ':' +
          _start.toIso8601String() +
          ':' +
          _end.toIso8601String() +
          ':' +
          _quantity.toString();
      await FtServicesRepository().requestIndependentBooking(
        serviceId: service.id,
        quantity: _quantity,
        start: _start,
        end: _end,
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        idempotencyKey: key,
      );
      if (mounted) await context.push('/my-hires');
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Hire request could not be submitted: ' + error.toString())));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Configure hire')),
        body: FutureBuilder<FtService?>(
          future: _service,
          builder: (context, snapshot) {
            final service = snapshot.data;
            if (snapshot.connectionState != ConnectionState.done)
              return const Center(child: CircularProgressIndicator());
            if (service == null)
              return const Center(child: Text('Service unavailable.'));
            return ListView(padding: const EdgeInsets.all(20), children: [
              Text(service.name,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800)),
              Text(service.currency +
                  ' ' +
                  service.basePrice.toStringAsFixed(2) +
                  ' / ' +
                  service.unit),
              const SizedBox(height: 24),
              ListTile(
                  title: const Text('Quantity'),
                  trailing: DropdownButton<int>(
                    value: _quantity,
                    items: List.generate(
                        service.totalQuantity.clamp(1, 20).toInt(),
                        (index) => DropdownMenuItem(
                            value: index + 1,
                            child: Text((index + 1).toString()))),
                    onChanged: (value) =>
                        setState(() => _quantity = value ?? 1),
                  )),
              _dateTile('Start date', _start,
                  (date) => setState(() => _start = date)),
              _dateTile(
                  'End date', _end, (date) => setState(() => _end = date)),
              TextField(
                  controller: _notes,
                  maxLines: 4,
                  decoration: const InputDecoration(
                      labelText: 'Additional requirements',
                      alignLabelWithHint: true)),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _submitting ? null : () => _submit(service),
                child:
                    Text(_submitting ? 'Submitting…' : 'Submit hire request'),
              ),
              const SizedBox(height: 8),
              const Text(
                  'This creates a request for review. It is not a confirmed reservation or payment.',
                  textAlign: TextAlign.center),
            ]);
          },
        ),
      );
  Widget _dateTile(
          String label, DateTime value, ValueChanged<DateTime> onPick) =>
      ListTile(
        title: Text(label),
        subtitle: Text(value.year.toString() +
            '-' +
            value.month.toString().padLeft(2, '0') +
            '-' +
            value.day.toString().padLeft(2, '0')),
        trailing: const Icon(Icons.calendar_today_rounded),
        onTap: () async {
          final picked = await showDatePicker(
              context: context,
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 730)),
              initialDate: value);
          if (picked != null) onPick(picked);
        },
      );
}
