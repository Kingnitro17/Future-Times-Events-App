double _quotationNumber(Object? value, String field) {
  if (value == null) return 0;
  if (value is num) {
    final parsed = value.toDouble();
    if (parsed.isFinite) return parsed;
  }
  final raw = value.toString().trim();
  final parsed = double.tryParse(raw);
  if (parsed != null && parsed.isFinite) return parsed;
  throw FormatException('Invalid quotation number for $field', value);
}

class ServiceQuotationLine {
  const ServiceQuotationLine({
    required this.id,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.discount,
    required this.lineTotal,
    this.hireDuration,
    this.pricingModel,
    this.taxRate = 0,
  });
  final String id;
  final String description;
  final int quantity;
  final double unitPrice;
  final double discount;
  final double lineTotal;
  final double? hireDuration;
  final String? pricingModel;
  final double taxRate;

  factory ServiceQuotationLine.fromJson(Map<String, dynamic> json) =>
      ServiceQuotationLine(
        id: json['id']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        quantity: int.tryParse('${json['quantity']}') ?? 0,
        unitPrice: _quotationNumber(json['unit_price'], 'unit_price'),
        discount: _quotationNumber(json['discount'], 'discount'),
        lineTotal: _quotationNumber(json['line_total'], 'line_total'),
        hireDuration: json['hire_duration'] == null
            ? null
            : _quotationNumber(json['hire_duration'], 'hire_duration'),
        pricingModel: json['pricing_model']?.toString(),
        taxRate: _quotationNumber(json['tax_rate'], 'tax_rate'),
      );
}

class ServiceQuotation {
  const ServiceQuotation({
    required this.id,
    required this.bookingId,
    required this.reference,
    required this.version,
    required this.status,
    required this.currency,
    required this.subtotal,
    required this.discountTotal,
    required this.deliveryTotal,
    required this.collectionTotal,
    required this.setupTotal,
    required this.taxTotal,
    required this.total,
    required this.depositRequired,
    required this.expiresAt,
    required this.createdAt,
    this.terms,
    this.customerResponse,
    this.sentAt,
    this.respondedAt,
    this.lines = const [],
  });
  final String id;
  final String bookingId;
  final String reference;
  final int version;
  final String status;
  final String currency;
  final double subtotal;
  final double discountTotal;
  final double deliveryTotal;
  final double collectionTotal;
  final double setupTotal;
  final double taxTotal;
  final double total;
  final double depositRequired;
  final DateTime expiresAt;
  final DateTime createdAt;
  final String? terms;
  final String? customerResponse;
  final DateTime? sentAt;
  final DateTime? respondedAt;
  final List<ServiceQuotationLine> lines;

  bool get isExpired => expiresAt.isBefore(DateTime.now().toUtc());
  bool get canRespond => status == 'sent' && !isExpired;

  factory ServiceQuotation.fromJson(Map<String, dynamic> json,
      {List<ServiceQuotationLine> lines = const []}) {
    final raw = json['lines'];
    return ServiceQuotation(
      id: json['id'].toString(),
      bookingId: json['booking_id'].toString(),
      reference:
          json['quotation_reference']?.toString() ?? json['id'].toString(),
      version: int.tryParse('${json['version']}') ?? 1,
      status: json['status']?.toString() ?? 'draft',
      currency: json['currency']?.toString() ?? '',
      subtotal: _quotationNumber(json['subtotal'], 'subtotal'),
      discountTotal: _quotationNumber(json['discount_total'], 'discount_total'),
      deliveryTotal: _quotationNumber(json['delivery_total'], 'delivery_total'),
      collectionTotal: _quotationNumber(json['collection_total'], 'collection_total'),
      setupTotal: _quotationNumber(json['setup_total'], 'setup_total'),
      taxTotal: _quotationNumber(json['tax_total'], 'tax_total'),
      total: _quotationNumber(json['total'], 'total'),
      depositRequired: _quotationNumber(json['deposit_required'], 'deposit_required'),
      expiresAt: DateTime.parse(json['expires_at'].toString()),
      createdAt: DateTime.parse(json['created_at'].toString()),
      terms: json['terms']?.toString(),
      customerResponse: json['customer_response']?.toString(),
      sentAt: _date(json['sent_at']),
      respondedAt: _date(json['responded_at']),
      lines: lines.isNotEmpty
          ? lines
          : raw is List
              ? raw
                  .map((row) => ServiceQuotationLine.fromJson(
                      Map<String, dynamic>.from(row as Map)))
                  .toList()
              : const [],
    );
  }
  static DateTime? _date(Object? value) =>
      value == null ? null : DateTime.tryParse(value.toString());
}
