import 'package:flutter_test/flutter_test.dart';
import 'package:future_times_events/data/models/service_quotation.dart';

void main() {
  test('parses numeric quotation line values', () {
    final line = ServiceQuotationLine.fromJson({
      'id': 'line-1',
      'description': 'Lighting',
      'quantity': 2,
      'unit_price': '125.50',
      'discount': 5,
      'line_total': 246,
      'hire_duration': '4',
      'tax_rate': 15,
    });

    expect(line.unitPrice, 125.5);
    expect(line.discount, 5);
    expect(line.lineTotal, 246);
    expect(line.hireDuration, 4);
    expect(line.taxRate, 15);
  });

  test('rejects malformed financial values instead of defaulting to zero', () {
    expect(
      () => ServiceQuotationLine.fromJson({
        'id': 'line-1',
        'description': 'Lighting',
        'quantity': 1,
        'unit_price': 'not-a-price',
        'discount': 0,
        'line_total': 0,
        'tax_rate': 0,
      }),
      throwsFormatException,
    );
  });
}
