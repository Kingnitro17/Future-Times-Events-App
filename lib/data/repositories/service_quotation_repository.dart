import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/service_quotation.dart';

class ServiceQuotationRepository {
  ServiceQuotationRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;
  final SupabaseClient _client;

  Future<ServiceQuotation?> getById(String id) async {
    final row = await _client
        .from('service_quotations')
        .select()
        .eq('id', id)
        .maybeSingle();
    if (row == null) return null;
    final lines = await _client
        .from('service_quotation_lines')
        .select()
        .eq('quotation_id', id)
        .order('sort_order');
    return ServiceQuotation.fromJson(Map<String, dynamic>.from(row),
        lines: (lines as List)
            .map((item) => ServiceQuotationLine.fromJson(
                Map<String, dynamic>.from(item as Map)))
            .toList());
  }

  Future<ServiceQuotation?> latestForBooking(String bookingId) async {
    final row = await _client
        .from('service_quotations')
        .select()
        .eq('booking_id', bookingId)
        .order('version', ascending: false)
        .limit(1)
        .maybeSingle();
    if (row == null) return null;
    return getById(row['id'].toString());
  }

  Future<String> createDraft({
    required String bookingId,
    required String currency,
    required DateTime expiresAt,
    String? terms,
    required double depositRequired,
    double delivery = 0,
    double collection = 0,
    double setup = 0,
    double tax = 0,
    required List<Map<String, dynamic>> lines,
  }) async {
    final result = await _client.rpc('admin_create_service_quotation', params: {
      'p_booking_id': bookingId,
      'p_currency': currency,
      'p_expires_at': expiresAt.toUtc().toIso8601String(),
      'p_terms': terms,
      'p_deposit_required': depositRequired,
      'p_delivery': delivery,
      'p_collection': collection,
      'p_setup': setup,
      'p_tax': tax,
      'p_lines': lines,
    });
    return result.toString();
  }

  Future<void> send(String quotationId) => _client.rpc(
        'admin_send_service_quotation',
        params: {'p_quotation_id': quotationId},
      );

  Future<void> respond(String quotationId, String response) => _client.rpc(
        'customer_respond_service_quotation',
        params: {'p_quotation_id': quotationId, 'p_response': response},
      );
}
