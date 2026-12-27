import 'package:credit_ledger_app/features/bills/data/invoice_numbering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('starts a new sequence for the financial year', () {
    expect(
      generateNextInvoiceNumber(DateTime(2026, 4, 1), const []),
      '001/26-27',
    );
  });

  test('uses the preceding financial year for January through March', () {
    expect(
      generateNextInvoiceNumber(DateTime(2027, 3, 31), const []),
      '001/26-27',
    );
  });

  test('increments the highest sequence for the matching financial year', () {
    expect(
      generateNextInvoiceNumber(DateTime(2026, 12, 27), const [
        '001/26-27',
        '008/26-27',
        '003/25-26',
        'ORD-20261227-000001',
        'not-an-invoice-number',
      ]),
      '009/26-27',
    );
  });
}
