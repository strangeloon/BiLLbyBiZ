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
    this.hsnCode,
    this.gstRate = 0,
    this.discountPercent = 0,
  });

  final String name;
  final String? sku;
  final String? hsnCode;
  final String unit;
  final double quantity;
  final double unitPrice;
  final double lineTotal;
  final double gstRate;
  final double discountPercent;
}

class BillInvoiceSeller {
  const BillInvoiceSeller({
    this.name = 'CHEM TECH',
    this.addressLine1 = '196E/4/4, Picnic Garden road.',
    this.addressLine2 = 'kolkata: 700039',
    this.stateName = 'West Bengal',
    this.stateCode = '19',
    this.gstin = '19AGUPM3707E1Z4',
    this.udyamNo = 'UDYAM-WB-18-0077420',
  });

  final String name;
  final String addressLine1;
  final String addressLine2;
  final String stateName;
  final String stateCode;
  final String gstin;
  final String udyamNo;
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
    this.partyAddressLine1,
    this.partyAddressLine2,
    this.partyStateName,
    this.partyStateCode,
    this.partyGstin,
    this.partyUdyamNo,
    this.seller = const BillInvoiceSeller(),
    this.deliveryNote,
    this.paymentTerms,
    this.supplierRef,
    this.otherRef,
    this.buyerOrderNo,
    this.buyerOrderDate,
    this.despatchDocNo,
    this.deliveryNoteDate,
    this.despatchedThrough,
    this.destination,
    this.termsOfDelivery,
    this.subtotal,
    this.cgstAmount,
    this.sgstAmount,
    this.roundOff,
    this.totalQuantity,
  });

  final String billNumber;
  final String billType;
  final DateTime billDate;
  final String partyName;
  final String? partyPhone;
  final String? partyAddressLine1;
  final String? partyAddressLine2;
  final String? partyStateName;
  final String? partyStateCode;
  final String? partyGstin;
  final String? partyUdyamNo;
  final BillInvoiceSeller seller;
  final List<BillInvoiceLine> lines;
  final double totalAmount;
  final double paidAmount;
  final String? deliveryNote;
  final String? paymentTerms;
  final String? supplierRef;
  final String? otherRef;
  final String? buyerOrderNo;
  final String? buyerOrderDate;
  final String? despatchDocNo;
  final String? deliveryNoteDate;
  final String? despatchedThrough;
  final String? destination;
  final String? termsOfDelivery;
  final double? subtotal;
  final double? cgstAmount;
  final double? sgstAmount;
  final double? roundOff;
  final double? totalQuantity;

  double get taxableSubtotal =>
      subtotal ?? lines.fold<double>(0, (sum, line) => sum + line.lineTotal);

  double get centralTax =>
      cgstAmount ??
      lines.fold<double>(
        0,
        (sum, line) => sum + line.lineTotal * line.gstRate / 200,
      );

  double get stateTax =>
      sgstAmount ??
      lines.fold<double>(
        0,
        (sum, line) => sum + line.lineTotal * line.gstRate / 200,
      );

  double get roundOffAmount =>
      roundOff ?? totalAmount - taxableSubtotal - centralTax - stateTax;

  double get quantityTotal =>
      totalQuantity ??
      lines.fold<double>(0, (sum, line) => sum + line.quantity);

  double get balanceDue => totalAmount - paidAmount;
}

class SavedInvoiceFile {
  const SavedInvoiceFile({required this.bytes, required this.path});

  final Uint8List bytes;
  final String path;
}

class BillInvoiceService {
  static final _indianCurrencyFormat = NumberFormat('#,##,##0.00', 'en_IN');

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
    final black = PdfColors.black;
    final border = pw.TableBorder.all(color: black, width: 0.45);
    final footerNotice = pw.Column(
      children: [
        pw.Text(
          'SUBJECT TO KOLKATA JURISDICTION',
          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(
          'This is a computer Generated invoice',
          style: const pw.TextStyle(fontSize: 8),
        ),
      ],
    );

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(22, 18, 22, 18),
        footer: (_) => pw.Center(child: footerNotice),
        build: (_) => [
          pw.Center(
            child: pw.Text(
              'TAX INVOICE',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.SizedBox(height: 4),
          _headerGrid(data, border),
          pw.SizedBox(height: 5),
          _lineItemsTable(data, border),
          pw.SizedBox(height: 4),
          _amountWordsRow(data, border),
          pw.SizedBox(height: 5),
          _taxSummaryTable(data, border),
          pw.SizedBox(height: 4),
          _taxWordsRow(data, border),
          pw.SizedBox(height: 7),
          _footer(data, border),
        ],
      ),
    );
    return document.save();
  }

  static pw.Widget _headerGrid(BillInvoiceData data, pw.TableBorder border) {
    final seller = data.seller;
    final metadataBorder = pw.TableBorder(
      horizontalInside: const pw.BorderSide(
        color: PdfColors.black,
        width: 0.45,
      ),
      verticalInside: const pw.BorderSide(color: PdfColors.black, width: 0.45),
    );
    return pw.Table(
      border: border,
      columnWidths: const {
        0: pw.FlexColumnWidth(1.05),
        1: pw.FlexColumnWidth(1),
      },
      children: [
        pw.TableRow(
          children: [
            _headerCell(
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    seller.name,
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  _small(seller.addressLine1),
                  _small(seller.addressLine2),
                  _small('GSTIN/UIN:${seller.gstin}'),
                  if (_present(seller.udyamNo))
                    _small('UDYAM: ${seller.udyamNo}'),
                  _small(
                    'State: ${seller.stateName}, code: ${seller.stateCode}',
                  ),
                ],
              ),
            ),
            pw.Table(
              border: metadataBorder,
              columnWidths: const {
                0: pw.FlexColumnWidth(1),
                1: pw.FlexColumnWidth(1),
              },
              children: [
                _metadataRow(
                  'Invoice No.',
                  data.billNumber,
                  'Dated',
                  DateFormat('dd-MMM-yy').format(data.billDate),
                ),
                _metadataRow(
                  'Delivery Note:',
                  data.deliveryNote,
                  'Mode/Terms of Payment',
                  data.paymentTerms,
                ),
                _metadataRow(
                  "Supplier's Ref.",
                  data.supplierRef,
                  'Other Ref.',
                  data.otherRef,
                ),
                _metadataRow(
                  'Buyer Order No.',
                  data.buyerOrderNo,
                  'Dated',
                  _dateLabel(data.buyerOrderDate),
                ),
                _metadataRow(
                  'Despatch Document No.',
                  data.despatchDocNo,
                  'Delivery Note Date',
                  _dateLabel(data.deliveryNoteDate),
                ),
                _metadataRow(
                  'Despatched through',
                  data.despatchedThrough,
                  'Destination',
                  data.destination,
                ),
              ],
            ),
          ],
        ),
        pw.TableRow(
          children: [
            _headerCell(
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _small('Buyer'),
                  _small(data.partyName, bold: true, fontSize: 10),
                  if (_present(data.partyAddressLine1))
                    _small(data.partyAddressLine1!),
                  if (_present(data.partyAddressLine2))
                    _small(data.partyAddressLine2!),
                  if (_present(data.partyStateName))
                    _small(data.partyStateName!),
                  if (_present(data.partyStateName) ||
                      _present(data.partyStateCode))
                    _small(
                      'State Name: ${data.partyStateName ?? ''}, code: '
                      '${data.partyStateCode ?? ''}',
                    ),
                  if (_present(data.partyGstin))
                    _small('GSTIN/UIN:${data.partyGstin}'),
                ],
              ),
            ),
            _headerCell(
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _small('Terms of Delivery'),
                  _small(data.termsOfDelivery ?? ''),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  static pw.TableRow _metadataRow(
    String leftLabel,
    String? leftValue,
    String rightLabel,
    String? rightValue,
  ) {
    return pw.TableRow(
      children: [
        _labelValue(leftLabel, leftValue),
        _labelValue(rightLabel, rightValue),
      ],
    );
  }

  static pw.Widget _labelValue(String label, String? value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(4, 3, 4, 3),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _small(label, fontSize: 6.5),
          _small(value ?? '', bold: true, fontSize: 7.5),
        ],
      ),
    );
  }

  static pw.Widget _headerCell(pw.Widget child) =>
      pw.Padding(padding: const pw.EdgeInsets.all(5), child: child);

  static pw.Widget _lineItemsTable(
    BillInvoiceData data,
    pw.TableBorder border,
  ) {
    const headers = [
      'Sl No',
      'Description of Goods',
      'HSN/SAC',
      'GST Rate',
      'Quantity',
      'Rate',
      'per',
      'Disc%',
      'Amount',
    ];
    final visibleLineRows = data.lines.length > 8 ? data.lines.length : 8;
    final rows = <List<String>>[
      for (var index = 0; index < data.lines.length; index++)
        _invoiceLineRow(index + 1, data.lines[index]),
      for (var index = data.lines.length; index < visibleLineRows; index++)
        List.filled(headers.length, ''),
      _summaryLine('Subtotal', _money(data.taxableSubtotal)),
      _summaryLine('CGST (${_taxRateLabel(data)})', _money(data.centralTax)),
      _summaryLine('SGST (${_taxRateLabel(data)})', _money(data.stateTax)),
      _summaryLine('Round On/Off', _money(data.roundOffAmount)),
      [
        '',
        'Total',
        '',
        '',
        _quantity(data.quantityTotal),
        '',
        _totalUnit(data.lines),
        '',
        _money(data.totalAmount),
      ],
    ];
    return pw.Table(
      border: border,
      columnWidths: const {
        0: pw.FlexColumnWidth(0.5),
        1: pw.FlexColumnWidth(2.1),
        2: pw.FlexColumnWidth(0.8),
        3: pw.FlexColumnWidth(0.75),
        4: pw.FlexColumnWidth(0.9),
        5: pw.FlexColumnWidth(0.85),
        6: pw.FlexColumnWidth(0.55),
        7: pw.FlexColumnWidth(0.6),
        8: pw.FlexColumnWidth(1.1),
      },
      children: [
        _invoiceTableRow(headers, header: true),
        for (var index = 0; index < rows.length; index++)
          _invoiceTableRow(
            rows[index],
            bold: index == rows.length - 1,
            blank: index >= data.lines.length && index < visibleLineRows,
          ),
      ],
    );
  }

  static pw.TableRow _invoiceTableRow(
    List<String> values, {
    bool header = false,
    bool bold = false,
    bool blank = false,
  }) {
    return pw.TableRow(
      children: [
        for (var index = 0; index < values.length; index++)
          pw.Padding(
            padding: pw.EdgeInsets.symmetric(
              horizontal: 2,
              vertical: blank ? 7 : 3,
            ),
            child: pw.Align(
              alignment: switch (index) {
                0 || 2 || 6 => pw.Alignment.center,
                3 || 4 || 5 || 7 || 8 => pw.Alignment.centerRight,
                _ => pw.Alignment.centerLeft,
              },
              child: pw.Text(
                values[index],
                style: pw.TextStyle(
                  fontSize: 6.5,
                  fontWeight: header || bold ? pw.FontWeight.bold : null,
                ),
              ),
            ),
          ),
      ],
    );
  }

  static List<String> _invoiceLineRow(int index, BillInvoiceLine line) => [
    '$index',
    line.name,
    line.hsnCode ?? '',
    '${_quantity(line.gstRate)}%',
    '${_quantity(line.quantity)} ${line.unit}',
    _money(line.unitPrice),
    line.unit,
    line.discountPercent > 0 ? '${_quantity(line.discountPercent)}%' : '',
    _money(line.lineTotal),
  ];

  static List<String> _summaryLine(String label, String amount) => [
    '',
    label,
    '',
    '',
    '',
    '',
    '',
    '',
    amount,
  ];

  static pw.Widget _amountWordsRow(
    BillInvoiceData data,
    pw.TableBorder border,
  ) {
    return pw.Table(
      border: border,
      columnWidths: const {0: pw.FlexColumnWidth(4), 1: pw.FlexColumnWidth(1)},
      children: [
        pw.TableRow(
          children: [
            _boxed(
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _small('Amount Chargeable(in words)'),
                  _small(
                    'INR ${indianNumberWords(data.totalAmount.round())} Only',
                    bold: true,
                  ),
                ],
              ),
            ),
            _boxed(
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: _small('E.&O.E'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  static pw.Widget _taxSummaryTable(
    BillInvoiceData data,
    pw.TableBorder border,
  ) {
    final groups = <String, _HsnTaxSummary>{};
    for (final line in data.lines) {
      final hsn = line.hsnCode?.trim() ?? '';
      final group = groups.putIfAbsent(hsn, () => _HsnTaxSummary(line.gstRate));
      group.taxable += line.lineTotal;
      group.cgst += line.lineTotal * line.gstRate / 200;
      group.sgst += line.lineTotal * line.gstRate / 200;
      if (group.rate != line.gstRate) {
        group.rate = -1;
      }
    }
    final sortedGroups = groups.entries.toList()
      ..sort((first, second) => first.key.compareTo(second.key));
    final rows = <pw.Widget>[
      _taxGroupHeader(border),
      _taxColumnHeader(border),
      for (final entry in sortedGroups)
        _taxRow(border, [
          entry.key,
          _money(entry.value.taxable),
          entry.value.rate < 0 ? '-' : '${_quantity(entry.value.rate / 2)}%',
          _money(entry.value.cgst),
          entry.value.rate < 0 ? '-' : '${_quantity(entry.value.rate / 2)}%',
          _money(entry.value.sgst),
          _money(entry.value.cgst + entry.value.sgst),
        ]),
      for (var index = 0; index < 5; index++)
        _taxRow(border, List.filled(7, '')),
      _taxRow(border, [
        'Total',
        _money(data.taxableSubtotal),
        '',
        _money(data.centralTax),
        '',
        _money(data.stateTax),
        _money(data.centralTax + data.stateTax),
      ], bold: true),
    ];
    return pw.Column(children: rows);
  }

  static pw.Widget _taxGroupHeader(pw.TableBorder border) {
    return pw.Row(
      children: [
        _taxCell('', 1, border, bold: true),
        _taxCell('', 1, border, bold: true),
        pw.Expanded(
          flex: 2,
          child: _boxed(pw.Center(child: _small('Central Tax', bold: true))),
        ),
        pw.Expanded(
          flex: 2,
          child: _boxed(pw.Center(child: _small('State Tax', bold: true))),
        ),
        _taxCell('', 1, border, bold: true),
      ],
    );
  }

  static pw.Widget _taxColumnHeader(pw.TableBorder border) {
    final labels = [
      'HSN/SAC',
      'Taxable value',
      'Rate',
      'Amount',
      'Rate',
      'Amount',
      'Total Tax Amount',
    ];
    const flex = [1, 1, 1, 1, 1, 1, 1];
    return pw.Row(
      children: [
        for (var index = 0; index < labels.length; index++)
          pw.Expanded(
            flex: flex[index],
            child: _boxed(pw.Center(child: _small(labels[index], bold: true))),
          ),
      ],
    );
  }

  static pw.Widget _taxRow(
    pw.TableBorder border,
    List<String> values, {
    bool bold = false,
  }) {
    return pw.Row(
      children: [
        for (final value in values)
          pw.Expanded(
            child: _boxed(
              pw.Align(
                alignment: value.isEmpty
                    ? pw.Alignment.centerLeft
                    : pw.Alignment.centerRight,
                child: _small(value, bold: bold),
              ),
            ),
          ),
      ],
    );
  }

  static pw.Widget _taxCell(
    String text,
    int flex,
    pw.TableBorder border, {
    bool bold = false,
  }) {
    return pw.Expanded(
      flex: flex,
      child: _boxed(pw.Center(child: _small(text, bold: bold))),
    );
  }

  static pw.Widget _taxWordsRow(BillInvoiceData data, pw.TableBorder border) {
    final tax = data.centralTax + data.stateTax;
    return _boxed(
      pw.Row(
        children: [
          _small('Tax Amount (in word):', bold: true),
          pw.SizedBox(width: 6),
          pw.Expanded(
            child: _small('INR ${indianAmountWords(tax)} only', bold: true),
          ),
        ],
      ),
    );
  }

  static pw.Widget _footer(BillInvoiceData data, pw.TableBorder border) {
    const internalLine = pw.BorderSide(color: PdfColors.black, width: 0.45);
    return pw.Column(
      children: [
        pw.Table(
          border: border,
          columnWidths: const {
            0: pw.FlexColumnWidth(1.6),
            1: pw.FlexColumnWidth(1),
          },
          children: [
            pw.TableRow(
              children: [
                pw.Table(
                  border: const pw.TableBorder(horizontalInside: internalLine),
                  children: [
                    pw.TableRow(
                      children: [
                        _footerCell(
                          pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              _small('Remarks:', bold: true),
                              _small('Please pay by A/C payee Cheque only.'),
                            ],
                          ),
                        ),
                      ],
                    ),
                    pw.TableRow(
                      children: [
                        _footerCell(
                          pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              _small('Declaration:', bold: true),
                              _small(
                                'We declare that this invoice shows the actual '
                                'price of the goods described and that all '
                                'particulars are true and correct',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                _footerCell(
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _small("Company's Bank Details", bold: true),
                      _small('Bank Name: PUNJAB NATIONAL BANK OD ACCOUNT'),
                      _small('A/C NO: 2251108700000349'),
                      _small(
                        'Branch & IFS code: BONDEL ROAD, '
                        'GARIAHAT/PUNB0225110',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        pw.Table(
          border: border,
          columnWidths: const {
            0: pw.FlexColumnWidth(1),
            1: pw.FlexColumnWidth(1),
          },
          children: [
            pw.TableRow(
              children: [
                _footerCell(
                  pw.Container(
                    height: 34,
                    alignment: pw.Alignment.bottomLeft,
                    child: _small("Customer's Seal and Signature"),
                  ),
                ),
                _footerCell(
                  pw.Container(
                    height: 34,
                    alignment: pw.Alignment.bottomRight,
                    child: pw.Column(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        _small('for ${data.seller.name}', bold: true),
                        _small('Authorised Signatory'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  static pw.Widget _footerCell(pw.Widget child) =>
      pw.Padding(padding: const pw.EdgeInsets.all(5), child: child);

  static pw.Widget _boxed(pw.Widget child) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(5),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.black, width: 0.45),
      ),
      child: child,
    );
  }

  static pw.Widget _small(
    String value, {
    bool bold = false,
    double fontSize = 7.5,
  }) {
    return pw.Text(
      value,
      style: pw.TextStyle(
        fontSize: fontSize,
        fontWeight: bold ? pw.FontWeight.bold : null,
      ),
    );
  }

  static String _dateLabel(String? value) {
    if (!_present(value)) {
      return '';
    }
    final parsed = DateTime.tryParse(value!);
    if (parsed != null) {
      return DateFormat('dd-MMM-yy').format(parsed);
    }
    return value;
  }

  static String _taxRateLabel(BillInvoiceData data) {
    final rates = data.lines.map((line) => line.gstRate).toSet();
    if (rates.length != 1) {
      return 'GST';
    }
    return '${_quantity(rates.single / 2)}%';
  }

  static String _commonUnit(List<BillInvoiceLine> lines) {
    if (lines.isEmpty) {
      return '';
    }
    final units = lines.map((line) => line.unit).toSet();
    return units.length == 1 ? units.single : '';
  }

  static String _totalUnit(List<BillInvoiceLine> lines) {
    final unit = _commonUnit(lines);
    return switch (unit.toLowerCase()) {
      'kg' || 'kgs' => 'kgs',
      _ => unit,
    };
  }

  static bool _present(String? value) => value?.trim().isNotEmpty == true;

  static String _money(double amount) => _indianCurrencyFormat.format(amount);

  static String _quantity(double quantity) {
    return quantity == quantity.roundToDouble()
        ? quantity.toStringAsFixed(0)
        : quantity.toString();
  }
}

class _HsnTaxSummary {
  _HsnTaxSummary(this.rate);

  double rate;
  double taxable = 0;
  double cgst = 0;
  double sgst = 0;
}

String indianAmountWords(double amount) {
  final absoluteCents = (amount.abs() * 100).round();
  final rupees = absoluteCents ~/ 100;
  final paise = absoluteCents % 100;
  final rupeeWords = indianNumberWords(rupees);
  final paiseWords = paise == 0 ? '' : ' and ${indianNumberWords(paise)} Paise';
  final sign = amount < 0 ? 'Minus ' : '';
  return '$sign$rupeeWords$paiseWords';
}

String indianNumberWords(int value) {
  if (value == 0) {
    return 'Zero';
  }
  if (value < 0) {
    return 'Minus ${indianNumberWords(-value)}';
  }
  final parts = <String>[];
  var remaining = value;
  for (final (divisor, label) in const [
    (10000000, 'Crore'),
    (100000, 'Lakh'),
    (1000, 'Thousand'),
  ]) {
    final count = remaining ~/ divisor;
    if (count > 0) {
      parts.add('${_underThousandWords(count)} $label');
      remaining %= divisor;
    }
  }
  if (remaining > 0) {
    parts.add(_underThousandWords(remaining));
  }
  return parts.join(' ');
}

String _underThousandWords(int value) {
  const ones = [
    'Zero',
    'One',
    'Two',
    'Three',
    'Four',
    'Five',
    'Six',
    'Seven',
    'Eight',
    'Nine',
    'Ten',
    'Eleven',
    'Twelve',
    'Thirteen',
    'Fourteen',
    'Fifteen',
    'Sixteen',
    'Seventeen',
    'Eighteen',
    'Nineteen',
  ];
  const tens = [
    '',
    '',
    'Twenty',
    'Thirty',
    'Forty',
    'Fifty',
    'Sixty',
    'Seventy',
    'Eighty',
    'Ninety',
  ];
  final words = <String>[];
  var remaining = value;
  final hundreds = remaining ~/ 100;
  if (hundreds > 0) {
    words.add('${ones[hundreds]} Hundred');
    remaining %= 100;
  }
  if (remaining >= 20) {
    words.add(tens[remaining ~/ 10]);
    remaining %= 10;
  }
  if (remaining > 0) {
    words.add(ones[remaining]);
  }
  return words.join(' ');
}
