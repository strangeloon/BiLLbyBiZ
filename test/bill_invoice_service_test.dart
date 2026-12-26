import 'dart:convert';

import 'package:credit_ledger_app/features/bills/data/bill_invoice_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('builds an invoice PDF for the selected bill and party', () async {
    final service = BillInvoiceService();
    final bytes = await service.buildPdf(
      BillInvoiceData(
        billNumber: 'ORD-20260101-001',
        billType: 'order',
        billDate: DateTime(2026, 1, 1),
        partyName: 'Asha Customer',
        partyPhone: '9876543210',
        lines: const [
          BillInvoiceLine(
            name: 'Widget',
            sku: 'W-1',
            unit: 'each',
            quantity: 2,
            unitPrice: 15,
            lineTotal: 30,
          ),
        ],
        totalAmount: 30,
        paidAmount: 10,
      ),
    );

    expect(bytes.take(5), ascii.encode('%PDF-'));
  });
}
