import 'dart:convert';

import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/features/bills/data/bill_invoice_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('company UDYAM defaults to the seller registration number', () {
    const udyam = 'UDYAM-WB-18-0077420';
    expect(BusinessSettings().udyamNo, udyam);
    expect(BusinessSettings.fromMap({'udyam_no': ''}).udyamNo, udyam);
    expect(BillInvoiceSeller().udyamNo, udyam);
  });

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

  test(
    'builds the reference tax invoice with exact GST and rounded total',
    () async {
      final totals = BillTotals.calculate(const [
        BillLine(
          productId: 1,
          quantity: 22.5,
          unitPrice: 765,
          hsnCode: '32041217',
          gstRate: 18,
        ),
        BillLine(
          productId: 2,
          quantity: 4.5,
          unitPrice: 785,
          hsnCode: '32041217',
          gstRate: 18,
        ),
      ]);

      expect(totals.subtotal, 20745);
      expect(totals.cgstAmount, 1867.05);
      expect(totals.sgstAmount, 1867.05);
      expect(totals.roundOff, -0.10);
      expect(totals.grandTotal, 24479);
      expect(totals.totalQuantity, 27);
      expect(
        indianNumberWords(24479),
        'Twenty Four Thousand Four Hundred Seventy Nine',
      );
      expect(
        indianAmountWords(totals.cgstAmount + totals.sgstAmount),
        'Three Thousand Seven Hundred Thirty Four and Ten Paise',
      );

      final bytes = await BillInvoiceService().buildPdf(
        BillInvoiceData(
          billNumber: '040/26-27',
          billType: 'order',
          billDate: DateTime(2026, 9, 4),
          partyName: 'WARSHI ENTERPRISE',
          partyAddressLine1: '4A GJ KHAN ROAD',
          partyAddressLine2: 'kolkata: 700039',
          partyStateName: 'west bengal, india',
          partyStateCode: '19',
          partyGstin: '19ACZPA2509B1ZR',
          partyUdyamNo: 'BUYER-UDYAM-MUST-NOT-BE-SHOWN',
          lines: const [
            BillInvoiceLine(
              name: 'Dermacron Brown GG',
              hsnCode: '32041217',
              unit: 'Kg',
              quantity: 22.5,
              unitPrice: 765,
              lineTotal: 17212.5,
              gstRate: 18,
            ),
            BillInvoiceLine(
              name: 'Dermacron Brown DR',
              hsnCode: '32041217',
              unit: 'Kg',
              quantity: 4.5,
              unitPrice: 785,
              lineTotal: 3532.5,
              gstRate: 18,
            ),
          ],
          totalAmount: totals.grandTotal,
          paidAmount: 0,
          subtotal: totals.subtotal,
          cgstAmount: totals.cgstAmount,
          sgstAmount: totals.sgstAmount,
          roundOff: totals.roundOff,
          totalQuantity: totals.totalQuantity,
        ),
      );

      expect(bytes.take(5), ascii.encode('%PDF-'));
    },
  );
}
