import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class BillInvoiceLine {
  const BillInvoiceLine({
    required this.name,
    required this.unit,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    this.sku,
  });

  final String name;
  final String? sku;
  final String unit;
  final double quantity;
  final double unitPrice;
  final double lineTotal;
}

class BillInvoiceData {
  const BillInvoiceData({
    required this.billNumber,
    required this.billType,
    required this.billDate,
    required this.partyName,
    required this.lines,
    required this.totalAmount,
    required this.paidAmount,
    this.partyPhone,
  });

  final String billNumber;
  final String billType;
  final DateTime billDate;
  final String partyName;
  final String? partyPhone;
  final List<BillInvoiceLine> lines;
  final double totalAmount;
  final double paidAmount;

  double get balanceDue => totalAmount - paidAmount;
}

class SavedInvoiceFile {
  const SavedInvoiceFile({required this.bytes, required this.path});

  final Uint8List bytes;
  final String path;
}

class BillInvoiceService {
  Future<SavedInvoiceFile> createAndSave(BillInvoiceData data) async {
    final bytes = await buildPdf(data);
    final appDirectory = await getApplicationDocumentsDirectory();
    final invoiceDirectory = Directory(
      path.join(appDirectory.path, 'credit_ledger', 'bills'),
    );
    await invoiceDirectory.create(recursive: true);
    final safeBillNumber = data.billNumber.replaceAll(
      RegExp(r'[^A-Za-z0-9_-]'),
      '_',
    );
    final filePath = path.join(invoiceDirectory.path, '$safeBillNumber.pdf');
    await File(filePath).writeAsBytes(bytes, flush: true);
    return SavedInvoiceFile(bytes: bytes, path: filePath);
  }

  Future<void> delete(String filePath) => File(filePath).delete();

  Future<Uint8List> buildPdf(BillInvoiceData data) async {
    final document = pw.Document();
    final accent = PdfColor.fromHex('#1D4ED8');
    final muted = PdfColor.fromHex('#64748B');
    final border = PdfColor.fromHex('#E2E8F0');
    final isPurchase = data.billType == 'purchase';
    final billLabel = isPurchase ? 'PURCHASE BILL' : 'ORDER BILL';

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 42, 40, 42),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 16),
          child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: pw.TextStyle(color: muted, fontSize: 9),
          ),
        ),
        build: (context) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Your Business Name',
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: accent,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Business invoice',
                    style: pw.TextStyle(color: muted, fontSize: 10),
                  ),
                ],
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: pw.BoxDecoration(
                  color: accent,
                  borderRadius: pw.BorderRadius.circular(5),
                ),
                child: pw.Text(
                  billLabel,
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 25),
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: border),
              borderRadius: pw.BorderRadius.circular(7),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _detail('BILL NUMBER', data.billNumber, accent),
                _detail(
                  'DATE',
                  DateFormat('dd MMM yyyy').format(data.billDate),
                  accent,
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            isPurchase ? 'SUPPLIER' : 'CUSTOMER',
            style: pw.TextStyle(
              color: muted,
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 5),
          pw.Text(
            data.partyName,
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          if (data.partyPhone?.trim().isNotEmpty == true) ...[
            pw.SizedBox(height: 3),
            pw.Text(
              data.partyPhone!,
              style: pw.TextStyle(color: muted, fontSize: 10),
            ),
          ],
          pw.SizedBox(height: 20),
          pw.TableHelper.fromTextArray(
            headers: const ['ITEM', 'QTY', 'RATE', 'AMOUNT'],
            data: data.lines
                .map(
                  (line) => [
                    [
                      line.name,
                      if (line.sku?.trim().isNotEmpty == true)
                        'SKU: ${line.sku}',
                    ].join('\n'),
                    '${_quantity(line.quantity)} ${line.unit}',
                    _money(line.unitPrice),
                    _money(line.lineTotal),
                  ],
                )
                .toList(),
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
            ),
            headerDecoration: pw.BoxDecoration(color: accent),
            headerPadding: const pw.EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 9,
            ),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 8,
            ),
            border: pw.TableBorder(
              horizontalInside: pw.BorderSide(color: border, width: 0.6),
              bottom: pw.BorderSide(color: border, width: 0.6),
            ),
            columnWidths: {
              0: const pw.FlexColumnWidth(3.5),
              1: const pw.FlexColumnWidth(1.6),
              2: const pw.FlexColumnWidth(1.7),
              3: const pw.FlexColumnWidth(1.8),
            },
            cellAlignments: {
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
            },
            headerAlignments: {
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 18),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Container(
              width: 225,
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F8FAFC'),
                border: pw.Border.all(color: border),
                borderRadius: pw.BorderRadius.circular(7),
              ),
              child: pw.Column(
                children: [
                  _amountRow('Total', data.totalAmount, muted),
                  pw.SizedBox(height: 8),
                  _amountRow('Paid', data.paidAmount, muted),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 9),
                    child: pw.Divider(color: border, height: 1),
                  ),
                  _amountRow(
                    'Remaining Credit Balance',
                    data.balanceDue,
                    accent,
                    bold: true,
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 28),
          pw.Text(
            'Thank you for your business.',
            style: pw.TextStyle(color: muted, fontSize: 10),
          ),
        ],
      ),
    );

    return document.save();
  }

  static pw.Widget _detail(String label, String value, PdfColor accent) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            color: accent,
            fontSize: 8,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 5),
        pw.Text(
          value,
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
        ),
      ],
    );
  }

  static pw.Widget _amountRow(
    String label,
    double amount,
    PdfColor color, {
    bool bold = false,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Expanded(
          child: pw.Text(
            label,
            style: pw.TextStyle(
              color: color,
              fontSize: 9,
              fontWeight: bold ? pw.FontWeight.bold : null,
            ),
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Text(
          _money(amount),
          style: pw.TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: bold ? pw.FontWeight.bold : null,
          ),
        ),
      ],
    );
  }

  static String _money(double amount) => 'INR ${amount.toStringAsFixed(2)}';

  static String _quantity(double quantity) {
    return quantity == quantity.roundToDouble()
        ? quantity.toStringAsFixed(0)
        : quantity.toString();
  }
}
