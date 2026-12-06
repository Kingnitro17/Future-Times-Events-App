import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/ft_service_booking.dart';
import '../../../data/repositories/ft_services_repository.dart';
import '../../../data/repositories/service_quotation_repository.dart';

class QuotationStudioScreen extends StatefulWidget {
  const QuotationStudioScreen({super.key, required this.bookingId});
  final String bookingId;
  @override
  State<QuotationStudioScreen> createState() => _QuotationStudioScreenState();
}

class _QuotationStudioScreenState extends State<QuotationStudioScreen> {
  final _repo = ServiceQuotationRepository();
  final _bookingRepo = FtServicesRepository();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final _terms = TextEditingController();
  late Future<FtServiceBooking?> _booking;
  DateTime _expiry = DateTime.now().add(const Duration(days: 7));
  bool _saving = false;
  String? _draftId;
  @override
  void initState() {
    super.initState();
    _booking = _bookingRepo.getBooking(widget.bookingId);
  }

  @override
  void dispose() {
    _description.dispose();
    _price.dispose();
    _terms.dispose();
    super.dispose();
  }

  Future<void> _createAndSend(FtServiceBooking booking) async {
    final price = double.tryParse(_price.text.trim());
    if (_description.text.trim().isEmpty || price == null || price < 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Enter a description and valid unit price.')));
      return;
    }
    setState(() => _saving = true);
    try {
      final id = _draftId ??= await _repo.createDraft(
          bookingId: booking.id,
          currency: booking.currency,
          expiresAt: _expiry,
          terms: _terms.text.trim().isEmpty ? null : _terms.text.trim(),
          depositRequired: booking.depositAmount,
          lines: [
            {
              'description': _description.text.trim(),
              'service_id': booking.serviceId,
              'quantity': booking.quantity,
              'unit_price': price,
              'discount': 0,
              'tax_rate': 0,
              'line_total': price * booking.quantity,
              'sort_order': 0
            }
          ]);
      await _repo.send(id);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(_draftId == null
                ? 'Quotation was not created: $e'
                : 'Draft saved but sending failed. Retry to send: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Quotation Studio')),
      body: FutureBuilder<FtServiceBooking?>(
          future: _booking,
          builder: (context, snapshot) {
            final booking = snapshot.data;
            if (booking == null)
              return Center(
                  child: snapshot.hasError
                      ? Text('Booking unavailable: ${snapshot.error}')
                      : const CircularProgressIndicator());
            return ListView(padding: const EdgeInsets.all(20), children: [
              Text('Quote ${booking.bookingReference ?? booking.id}',
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w900)),
              Text(
                  '${booking.serviceName ?? 'Service'} · Qty ${booking.quantity}'),
              if ((booking.notes ?? '').isNotEmpty) Text(booking.notes!),
              const SizedBox(height: 22),
              TextField(
                  controller: _description,
                  decoration: const InputDecoration(
                      labelText: 'Line item description')),
              TextField(
                  controller: _price,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: 'Unit price (${booking.currency})')),
              TextField(
                  controller: _terms,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Terms')),
              const SizedBox(height: 18),
              Text(
                  'Preview total: ${booking.currency} ${((double.tryParse(_price.text) ?? 0) * booking.quantity).toStringAsFixed(2)}'),
              const SizedBox(height: 22),
              FilledButton(
                  onPressed: _saving ? null : () => _createAndSend(booking),
                  child:
                      Text(_saving ? 'Sending…' : 'Create and send quotation')),
              const SizedBox(height: 10),
              const Text(
                  'Totals are recalculated and authorized by the backend. This preview is not authoritative.',
                  textAlign: TextAlign.center)
            ]);
          }));
}
