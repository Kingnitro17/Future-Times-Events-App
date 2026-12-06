import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/service_quotation.dart';
import '../../data/repositories/service_quotation_repository.dart';

class QuotationDetailScreen extends StatefulWidget {
  const QuotationDetailScreen({super.key, required this.quotationId});
  final String quotationId;
  @override
  State<QuotationDetailScreen> createState() => _QuotationDetailScreenState();
}

class _QuotationDetailScreenState extends State<QuotationDetailScreen> {
  final _repo = ServiceQuotationRepository();
  late Future<ServiceQuotation?> _future;
  bool _working = false;
  @override
  void initState() {
    super.initState();
    _future = _repo.getById(widget.quotationId);
  }

  Future<void> _respond(String value) async {
    setState(() => _working = true);
    try {
      await _repo.respond(widget.quotationId, value);
      if (mounted) setState(() => _future = _repo.getById(widget.quotationId));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Quotation update failed: $e')));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Future Times quotation')),
        body: FutureBuilder<ServiceQuotation?>(
            future: _future,
            builder: (context, snapshot) {
              if (!snapshot.hasData)
                return Center(
                    child: snapshot.hasError
                        ? Text('Quotation unavailable: ${snapshot.error}')
                        : const CircularProgressIndicator());
              final q = snapshot.data;
              if (q == null)
                return const Center(
                    child:
                        Text('This quotation is unavailable or unauthorized.'));
              return ListView(padding: const EdgeInsets.all(20), children: [
                Image.asset('assets/images/appicon.png',
                    height: 56, alignment: Alignment.centerLeft),
                const SizedBox(height: 12),
                Text(q.reference,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w900)),
                Text('Booking ${q.bookingId} · Version ${q.version}'),
                const SizedBox(height: 18),
                ...q.lines.map((line) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(line.description),
                    subtitle: Text(
                        '${line.quantity} × ${q.currency} ${line.unitPrice.toStringAsFixed(2)}'),
                    trailing: Text(
                        '${q.currency} ${line.lineTotal.toStringAsFixed(2)}'))),
                const Divider(),
                _row('Subtotal',
                    '${q.currency} ${q.subtotal.toStringAsFixed(2)}'),
                _row('Discounts',
                    '${q.currency} ${q.discountTotal.toStringAsFixed(2)}'),
                _row('Total', '${q.currency} ${q.total.toStringAsFixed(2)}'),
                _row('Deposit required',
                    '${q.currency} ${q.depositRequired.toStringAsFixed(2)}'),
                _row('Status',
                    q.isExpired && q.status == 'sent' ? 'expired' : q.status),
                if (q.terms?.isNotEmpty == true) ...[
                  const SizedBox(height: 18),
                  const Text('Terms',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  Text(q.terms!)
                ],
                const SizedBox(height: 22),
                if (q.canRespond)
                  Row(children: [
                    Expanded(
                        child: OutlinedButton(
                            onPressed:
                                _working ? null : () => _respond('declined'),
                            child: const Text('Decline'))),
                    const SizedBox(width: 12),
                    Expanded(
                        child: FilledButton(
                            onPressed:
                                _working ? null : () => _respond('accepted'),
                            child: Text(
                                _working ? 'Updating…' : 'Accept quotation')))
                  ]),
                if (q.status == 'accepted')
                  const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: Text(
                          'Accepted. Payment is still separate and has not been marked as verified.')),
                const SizedBox(height: 12),
                OutlinedButton(
                    onPressed: () => context.push('/my-hires/${q.bookingId}'),
                    child: const Text('View related hire')),
              ]);
            }),
      );
  Widget _row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w800))
      ]));
}
