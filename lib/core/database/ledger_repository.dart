import 'package:sqflite/sqflite.dart';
import 'package:intl/intl.dart';

enum PartyType { customer, supplier, both }

enum BillType { purchase, order }

enum LedgerEntryType {
  receivableSale,
  payablePurchase,
  paymentIn,
  paymentOut,
  expense,
}

double _roundCurrency(double value) => (value * 100).roundToDouble() / 100;

class BillLine {
  const BillLine({
    required this.productId,
    required this.quantity,
    required this.unitPrice,
    this.hsnCode,
    this.gstRate = 0,
    this.discPct = 0,
  });

  final int productId;
  final double quantity;
  final double unitPrice;
  final String? hsnCode;
  final double gstRate;
  final double discPct;
}

class BillLineAmounts {
  const BillLineAmounts({
    required this.line,
    required this.taxableValue,
    required this.cgstAmount,
    required this.sgstAmount,
  });

  final BillLine line;
  final double taxableValue;
  final double cgstAmount;
  final double sgstAmount;
}

class BillTotals {
  const BillTotals({
    required this.lines,
    required this.subtotal,
    required this.cgstAmount,
    required this.sgstAmount,
    required this.roundOff,
    required this.grandTotal,
    required this.totalQuantity,
  });

  final List<BillLineAmounts> lines;
  final double subtotal;
  final double cgstAmount;
  final double sgstAmount;
  final double roundOff;
  final double grandTotal;
  final double totalQuantity;

  static BillTotals calculate(List<BillLine> lines) {
    if (lines.isEmpty) {
      throw ArgumentError('A bill must contain at least one line.');
    }
    final amounts = <BillLineAmounts>[];
    var subtotal = 0.0;
    var quantity = 0.0;
    final taxableByHsnAndRate = <(String?, double), double>{};
    for (final line in lines) {
      for (final (name, value) in [
        ('quantity', line.quantity),
        ('unitPrice', line.unitPrice),
        ('gstRate', line.gstRate),
        ('discPct', line.discPct),
      ]) {
        if (!value.isFinite) {
          throw ArgumentError.value(value, name, 'Must be finite.');
        }
      }
      if (line.quantity <= 0 ||
          line.unitPrice < 0 ||
          line.gstRate < 0 ||
          line.gstRate > 100 ||
          line.discPct < 0 ||
          line.discPct > 100) {
        throw ArgumentError('Invalid quantity, price, GST rate or discount.');
      }
      final gross = _roundCurrency(line.quantity * line.unitPrice);
      final taxable = _roundCurrency(gross * (1 - line.discPct / 100));
      final lineCgst = taxable * line.gstRate / 200;
      final lineSgst = lineCgst;
      amounts.add(
        BillLineAmounts(
          line: line,
          taxableValue: taxable,
          cgstAmount: lineCgst,
          sgstAmount: lineSgst,
        ),
      );
      subtotal += taxable;
      final taxKey = (line.hsnCode?.trim(), line.gstRate);
      taxableByHsnAndRate.update(
        taxKey,
        (value) => value + taxable,
        ifAbsent: () => taxable,
      );
      quantity += line.quantity;
    }
    subtotal = _roundCurrency(subtotal);
    final cgst = _roundCurrency(
      taxableByHsnAndRate.entries.fold<double>(
        0,
        (sum, entry) => sum + _roundCurrency(entry.value * entry.key.$2 / 200),
      ),
    );
    final sgst = cgst;
    final beforeRoundOff = _roundCurrency(subtotal + cgst + sgst);
    final grandTotal = beforeRoundOff.roundToDouble();
    return BillTotals(
      lines: amounts,
      subtotal: subtotal,
      cgstAmount: cgst,
      sgstAmount: sgst,
      roundOff: _roundCurrency(grandTotal - beforeRoundOff),
      grandTotal: grandTotal,
      totalQuantity: quantity,
    );
  }
}

class BillDraft {
  const BillDraft({
    required this.billNumber,
    required this.type,
    required this.partyId,
    required this.billDate,
    required this.lines,
    this.paidAmount = 0,
    this.pdfPath,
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
  });

  final String billNumber;
  final BillType type;
  final int partyId;
  final DateTime billDate;
  final List<BillLine> lines;
  final double paidAmount;
  final String? pdfPath;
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
}

class SavedBill {
  const SavedBill({
    required this.id,
    required this.totalAmount,
    required this.status,
    required this.hasNegativeStock,
  });

  final int id;
  final double totalAmount;
  final String status;
  final bool hasNegativeStock;
}

class BillRecord {
  const BillRecord({
    required this.id,
    required this.billNumber,
    required this.type,
    required this.partyId,
    required this.partyName,
    required this.partyPhone,
    required this.billDate,
    required this.totalAmount,
    required this.paidAmount,
    required this.status,
    required this.pdfPath,
    required this.lines,
    this.isActive = true,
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
    this.subtotal = 0,
    this.cgstAmount = 0,
    this.sgstAmount = 0,
    this.roundOff = 0,
    this.totalQuantity = 0,
    this.partyAddressLine1,
    this.partyAddressLine2,
    this.partyStateName,
    this.partyStateCode,
    this.partyGstin,
    this.partyUdyamNo,
  });

  final int id;
  final String billNumber;
  final BillType type;
  final int partyId;
  final String partyName;
  final String? partyPhone;
  final DateTime billDate;
  final double totalAmount;
  final double paidAmount;
  final String status;
  final bool isActive;
  final String? pdfPath;
  final List<BillItemRecord> lines;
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
  final double subtotal;
  final double cgstAmount;
  final double sgstAmount;
  final double roundOff;
  final double totalQuantity;
  final String? partyAddressLine1;
  final String? partyAddressLine2;
  final String? partyStateName;
  final String? partyStateCode;
  final String? partyGstin;
  final String? partyUdyamNo;

  double get balanceDue => totalAmount - paidAmount;
}

class BillItemRecord {
  const BillItemRecord({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.unit,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    required this.currentStock,
    this.hsnCode,
    this.gstRate = 18,
    this.discPct = 0,
  });

  final int productId;
  final String productName;
  final String? sku;
  final String unit;
  final double quantity;
  final double unitPrice;
  final double lineTotal;
  final double currentStock;
  final String? hsnCode;
  final double gstRate;
  final double discPct;
}

class BillDeletionResult {
  const BillDeletionResult({
    required this.hadNegativeStock,
    required this.balanceReversed,
  });

  final bool hadNegativeStock;
  final double balanceReversed;
}

class PartyBalance {
  const PartyBalance({
    required this.receivableBalance,
    required this.payableBalance,
  });

  final double receivableBalance;
  final double payableBalance;

  double get theyOweUs => receivableBalance;
  double get weOweThem => payableBalance;
  double get netReceivable => receivableBalance - payableBalance;
}

class PartySummary {
  const PartySummary({
    required this.id,
    required this.name,
    required this.phone,
    required this.type,
    required this.balance,
    this.openingBalance = 0,
    this.addressLine1,
    this.addressLine2,
    this.stateName,
    this.stateCode,
    this.gstin,
    this.udyamNo,
  });

  final int id;
  final String name;
  final String? phone;
  final PartyType type;
  final double balance;
  final double openingBalance;
  final String? addressLine1;
  final String? addressLine2;
  final String? stateName;
  final String? stateCode;
  final String? gstin;
  final String? udyamNo;
}

class LedgerActivity {
  const LedgerActivity({
    required this.entryType,
    required this.amount,
    required this.createdAt,
    required this.runningBalance,
    this.id,
    this.referenceBillId,
    this.billNumber,
    this.billType,
    this.notes,
  });

  final String entryType;
  final double amount;
  final DateTime createdAt;
  final double runningBalance;
  final int? id;
  final int? referenceBillId;
  final String? billNumber;
  final String? billType;
  final String? notes;

  bool get isManuallyEditable =>
      id != null &&
      referenceBillId == null &&
      const {'payment_in', 'payment_out', 'expense'}.contains(entryType);
}

class ExpenseRecord {
  const ExpenseRecord({
    required this.id,
    required this.amount,
    required this.createdAt,
    this.notes,
  });

  final int id;
  final double amount;
  final DateTime createdAt;
  final String? notes;
}

class ProductRecord {
  const ProductRecord({
    required this.id,
    required this.sku,
    required this.name,
    required this.unit,
    required this.stockQuantity,
    required this.reorderLevel,
    required this.defaultPrice,
    this.hsnCode,
    this.gstRate = 18,
  });

  final int id;
  final String? sku;
  final String name;
  final String unit;
  final double stockQuantity;
  final double reorderLevel;
  final double defaultPrice;
  final String? hsnCode;
  final double gstRate;

  bool get isLowStock => stockQuantity <= reorderLevel;
}

class ProductDeletionResult {
  const ProductDeletionResult({
    required this.deleted,
    this.activeBillNumbers = const [],
  });

  final bool deleted;
  final List<String> activeBillNumbers;
}

class CustomerOption {
  const CustomerOption({required this.id, required this.name});

  final int id;
  final String name;
}

class CustomerPriceRecord {
  const CustomerPriceRecord({
    required this.id,
    required this.partyId,
    required this.partyName,
    required this.customPrice,
    required this.updatedAt,
  });

  final int id;
  final int partyId;
  final String partyName;
  final double customPrice;
  final DateTime updatedAt;
}

class BusinessSettings {
  const BusinessSettings({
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

  Map<String, String> toMap() => {
    'name': name,
    'address_line1': addressLine1,
    'address_line2': addressLine2,
    'state_name': stateName,
    'state_code': stateCode,
    'gstin': gstin,
    'udyam_no': udyamNo,
  };

  factory BusinessSettings.fromMap(Map<String, String> values) {
    final defaults = const BusinessSettings().toMap();
    return BusinessSettings(
      name: values['name'] ?? defaults['name']!,
      addressLine1: values['address_line1'] ?? defaults['address_line1']!,
      addressLine2: values['address_line2'] ?? defaults['address_line2']!,
      stateName: values['state_name'] ?? defaults['state_name']!,
      stateCode: values['state_code'] ?? defaults['state_code']!,
      gstin: values['gstin'] ?? defaults['gstin']!,
      udyamNo: values['udyam_no']?.trim().isNotEmpty == true
          ? values['udyam_no']!
          : defaults['udyam_no']!,
    );
  }
}

class ArchiveRetentionSettings {
  const ArchiveRetentionSettings({
    this.autoPurgeEnabled = false,
    this.retentionUnit = 'never',
    this.retentionValue = 1,
    this.lastArchivePurgeAt,
  });

  final bool autoPurgeEnabled;
  final String retentionUnit;
  final int retentionValue;
  final DateTime? lastArchivePurgeAt;
}

class LedgerRepository {
  const LedgerRepository(this.database);

  final Database database;

  Future<ArchiveRetentionSettings> archiveRetentionSettings() async {
    final rows = await database.query('app_settings');
    final values = <String, String>{
      for (final row in rows)
        row['setting_key'] as String: row['setting_value'] as String,
    };
    return _archiveRetentionSettingsFrom(values);
  }

  Future<void> saveArchiveRetentionSettings(
    ArchiveRetentionSettings settings,
  ) async {
    if (!const {
      'never',
      'days',
      'months',
      'years',
    }.contains(settings.retentionUnit)) {
      throw ArgumentError.value(
        settings.retentionUnit,
        'retentionUnit',
        'Must be never, days, months, or years.',
      );
    }
    if (settings.retentionValue < 1) {
      throw ArgumentError.value(
        settings.retentionValue,
        'retentionValue',
        'Must be a positive integer.',
      );
    }
    final values = {
      'archive_auto_purge_enabled': settings.autoPurgeEnabled.toString(),
      'archive_retention_unit': settings.retentionUnit,
      'archive_retention_value': settings.retentionValue.toString(),
    };
    final batch = database.batch();
    for (final entry in values.entries) {
      batch.insert('app_settings', {
        'setting_key': entry.key,
        'setting_value': entry.value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<int> purgeArchivedBills({
    DateTime? now,
    bool manual = false,
    bool allArchived = false,
  }) async {
    if (allArchived && !manual) {
      throw ArgumentError.value(
        allArchived,
        'allArchived',
        'The all-archives purge is available only for manual runs.',
      );
    }
    final currentTime = now ?? DateTime.now();
    return database.transaction((transaction) async {
      final settingsRows = await transaction.query('app_settings');
      final settingsValues = <String, String>{
        for (final row in settingsRows)
          row['setting_key'] as String: row['setting_value'] as String,
      };
      final settings = _archiveRetentionSettingsFrom(settingsValues);
      if (!manual &&
          (!settings.autoPurgeEnabled || settings.retentionUnit == 'never')) {
        return 0;
      }

      final cutoffDate = _archiveCutoffDate(
        currentTime,
        settings.retentionUnit,
        settings.retentionValue,
      );
      final ageFilter = allArchived
          ? ''
          : '''
            AND date(
              CASE
                WHEN date(updated_at) > date(bill_date) THEN updated_at
                ELSE bill_date
              END
            ) < date(?)
          ''';
      final billRows = await transaction.rawQuery('''
        SELECT id
        FROM bills
        WHERE is_deleted = 0
          AND (
            is_active = 0
            OR LOWER(TRIM(status)) IN ('inactive', 'archived')
          )
          AND LOWER(TRIM(status)) NOT IN ('active', 'draft')
          $ageFilter
        ''', allArchived ? const [] : [cutoffDate.toIso8601String()]);
      final billIds = billRows
          .map((row) => row['id'] as int)
          .toList(growable: false);
      if (billIds.isNotEmpty) {
        final nowUtc = currentTime.toUtc().toIso8601String();
        for (var start = 0; start < billIds.length; start += 300) {
          final chunk = billIds.skip(start).take(300).toList();
          final placeholders = List.filled(chunk.length, '?').join(', ');
          await transaction.rawUpdate('''
            UPDATE bill_items
            SET is_deleted = 1
            WHERE bill_id IN ($placeholders) AND is_deleted = 0
            ''', chunk);
          await transaction.rawUpdate(
            '''
            UPDATE bills
            SET is_deleted = 1, sync_status = 'pending', updated_at = ?
            WHERE id IN ($placeholders) AND is_deleted = 0
            ''',
            [nowUtc, ...chunk],
          );
        }
      }

      await transaction.insert('app_settings', {
        'setting_key': 'last_archive_purge_at',
        'setting_value': currentTime.toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return billIds.length;
    });
  }

  Future<BusinessSettings> businessSettings() async {
    final rows = await database.query('app_settings');
    final values = <String, String>{
      for (final row in rows)
        row['setting_key'] as String: row['setting_value'] as String,
    };
    return BusinessSettings.fromMap(values);
  }

  Future<void> saveBusinessSettings(BusinessSettings settings) async {
    final batch = database.batch();
    for (final entry in settings.toMap().entries) {
      batch.insert('app_settings', {
        'setting_key': entry.key,
        'setting_value': entry.value.trim(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<bool> billNumberInUse(String billNumber) async {
    final matches = await database.query(
      'bills',
      columns: ['id'],
      where: 'bill_number = ? AND is_deleted = 0',
      whereArgs: [billNumber.trim()],
      limit: 1,
    );
    return matches.isNotEmpty;
  }

  Future<List<ProductRecord>> listProducts() async {
    final rows = await database.query(
      'products',
      orderBy: 'name COLLATE NOCASE',
    );
    return rows
        .map(
          (row) => ProductRecord(
            id: row['id'] as int,
            sku: row['sku'] as String?,
            name: row['name'] as String,
            unit: row['unit'] as String,
            stockQuantity: (row['stock_qty'] as num).toDouble(),
            reorderLevel: (row['reorder_level'] as num).toDouble(),
            defaultPrice: (row['default_price'] as num).toDouble(),
            hsnCode: row['hsn_code'] as String?,
            gstRate: (row['gst_rate'] as num).toDouble(),
          ),
        )
        .toList();
  }

  Future<List<CustomerOption>> listCustomers() async {
    final rows = await database.query(
      'parties',
      columns: ['id', 'name'],
      where: "is_active = 1 AND LOWER(TRIM(type)) IN ('customer', 'both')",
      orderBy: 'name COLLATE NOCASE',
    );
    final customersById = <int, CustomerOption>{};
    for (final row in rows) {
      final id = row['id'] as int;
      customersById.putIfAbsent(
        id,
        () => CustomerOption(id: id, name: row['name'] as String),
      );
    }
    return customersById.values.toList();
  }

  Future<List<CustomerPriceRecord>> listCustomerPrices(int productId) async {
    final rows = await database.rawQuery(
      '''
      SELECT
        customer_prices.id,
        customer_prices.party_id,
        parties.name AS party_name,
        customer_prices.custom_price,
        customer_prices.updated_at
      FROM customer_prices
      JOIN parties ON parties.id = customer_prices.party_id
      WHERE customer_prices.product_id = ?
        AND customer_prices.is_deleted = 0
        AND parties.is_active = 1
      ORDER BY parties.name COLLATE NOCASE
      ''',
      [productId],
    );
    return rows
        .map(
          (row) => CustomerPriceRecord(
            id: row['id'] as int,
            partyId: row['party_id'] as int,
            partyName: row['party_name'] as String,
            customPrice: (row['custom_price'] as num).toDouble(),
            updatedAt: DateTime.parse(row['updated_at'] as String),
          ),
        )
        .toList();
  }

  Future<List<PartySummary>> listParties() async {
    final rows = await database.rawQuery('''
      SELECT
        parties.id,
        parties.name,
        parties.phone,
        parties.type,
        parties.opening_balance,
        parties.address_line1,
        parties.address_line2,
        parties.state_name,
        parties.state_code,
        parties.gstin,
        parties.udyam_no,
        parties.opening_balance + COALESCE(SUM(CASE
          WHEN ledger_entries.entry_type IN ('receivable_sale', 'payment_out')
            THEN ledger_entries.amount
          WHEN ledger_entries.entry_type IN ('payable_purchase', 'payment_in')
            THEN -ledger_entries.amount
          ELSE 0
        END), 0) AS balance
      FROM parties
      LEFT JOIN ledger_entries
        ON ledger_entries.party_id = parties.id
       AND ledger_entries.is_deleted = 0
      WHERE parties.is_active = 1
      GROUP BY parties.id
      ORDER BY parties.name COLLATE NOCASE
    ''');
    return rows
        .map(
          (row) => PartySummary(
            id: row['id'] as int,
            name: row['name'] as String,
            phone: row['phone'] as String?,
            type: PartyType.values.byName(row['type'] as String),
            balance: (row['balance'] as num).toDouble(),
            openingBalance: (row['opening_balance'] as num).toDouble(),
            addressLine1: row['address_line1'] as String?,
            addressLine2: row['address_line2'] as String?,
            stateName: row['state_name'] as String?,
            stateCode: row['state_code'] as String?,
            gstin: row['gstin'] as String?,
            udyamNo: row['udyam_no'] as String?,
          ),
        )
        .toList();
  }

  Future<List<LedgerActivity>> partyLedger(int partyId) async {
    final parties = await database.query(
      'parties',
      columns: ['opening_balance'],
      where: 'id = ?',
      whereArgs: [partyId],
      limit: 1,
    );
    if (parties.isEmpty) {
      throw StateError('Party $partyId does not exist.');
    }
    var runningBalance = (parties.first['opening_balance'] as num).toDouble();
    final rows = await database.rawQuery(
      '''
      SELECT
        ledger_entries.id,
        ledger_entries.entry_type,
        ledger_entries.amount,
        ledger_entries.created_at,
        ledger_entries.notes,
        ledger_entries.reference_bill_id,
        bills.bill_number,
        bills.bill_type
      FROM ledger_entries
      LEFT JOIN bills ON bills.id = ledger_entries.reference_bill_id
      WHERE ledger_entries.party_id = ?
        AND ledger_entries.is_deleted = 0
      ORDER BY ledger_entries.created_at, ledger_entries.id
      ''',
      [partyId],
    );
    return rows.map((row) {
      final entryType = row['entry_type'] as String;
      final amount = (row['amount'] as num).toDouble();
      runningBalance += switch (entryType) {
        'receivable_sale' || 'payment_out' => amount,
        'payable_purchase' || 'payment_in' => -amount,
        _ => 0,
      };
      return LedgerActivity(
        id: row['id'] as int,
        entryType: entryType,
        amount: amount,
        createdAt: DateTime.parse(row['created_at'] as String),
        runningBalance: runningBalance,
        referenceBillId: row['reference_bill_id'] as int?,
        billNumber: row['bill_number'] as String?,
        billType: row['bill_type'] as String?,
        notes: row['notes'] as String?,
      );
    }).toList();
  }

  Future<int> createParty({
    required String name,
    required PartyType type,
    String? phone,
    String? addressLine1,
    String? addressLine2,
    String? stateName,
    String? stateCode,
    String? gstin,
    String? udyamNo,
    double openingBalance = 0,
  }) {
    _requireFinite(openingBalance, 'openingBalance');
    return database.insert('parties', {
      'name': name,
      'phone': phone,
      'type': type.name,
      'address_line1': addressLine1,
      'address_line2': addressLine2,
      'state_name': stateName,
      'state_code': stateCode,
      'gstin': gstin,
      'udyam_no': udyamNo,
      'opening_balance': openingBalance,
      'updated_at': _now(),
    });
  }

  Future<void> updateParty({
    required int id,
    required String name,
    required PartyType type,
    required double openingBalance,
    String? phone,
    String? addressLine1,
    String? addressLine2,
    String? stateName,
    String? stateCode,
    String? gstin,
    String? udyamNo,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Party name is required.');
    }
    _requireFinite(openingBalance, 'openingBalance');
    final updated = await database.update(
      'parties',
      {
        'name': trimmedName,
        'phone': phone?.trim().isEmpty == true ? null : phone?.trim(),
        'type': type.name,
        'address_line1': addressLine1?.trim().isEmpty == true
            ? null
            : addressLine1?.trim(),
        'address_line2': addressLine2?.trim().isEmpty == true
            ? null
            : addressLine2?.trim(),
        'state_name': stateName?.trim().isEmpty == true
            ? null
            : stateName?.trim(),
        'state_code': stateCode?.trim().isEmpty == true
            ? null
            : stateCode?.trim(),
        'gstin': gstin?.trim().isEmpty == true ? null : gstin?.trim(),
        'udyam_no': udyamNo?.trim().isEmpty == true ? null : udyamNo?.trim(),
        'opening_balance': openingBalance,
        'updated_at': _now(),
        'sync_status': 'pending',
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw StateError('Party $id does not exist.');
    }
  }

  Future<bool> deleteParty(int id) async {
    return database.transaction((transaction) async {
      final parties = await transaction.query(
        'parties',
        columns: ['id', 'is_active'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (parties.isEmpty) {
        throw StateError('Party $id does not exist.');
      }
      await transaction.update(
        'customer_prices',
        {'is_deleted': 1, 'sync_status': 'pending'},
        where: 'party_id = ?',
        whereArgs: [id],
      );
      await transaction.update(
        'bills',
        {'is_active': 0, 'sync_status': 'pending', 'updated_at': _now()},
        where: 'party_id = ?',
        whereArgs: [id],
      );
      await transaction.update(
        'ledger_entries',
        {'is_deleted': 1, 'sync_status': 'pending'},
        where: 'party_id = ?',
        whereArgs: [id],
      );
      await transaction.update(
        'parties',
        {
          'is_active': 0,
          'opening_balance': 0,
          'updated_at': _now(),
          'sync_status': 'pending',
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      return true;
    });
  }

  Future<void> updateManualLedgerEntry({
    required int entryId,
    required int partyId,
    required double amount,
    required DateTime entryDate,
    String? notes,
  }) async {
    _requireFinite(amount, 'amount');
    final roundedAmount = _roundCurrency(amount);
    if (roundedAmount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Amount must be positive.');
    }
    await database.transaction((transaction) async {
      final updated = await transaction.update(
        'ledger_entries',
        {
          'amount': roundedAmount,
          'created_at': entryDate.toUtc().toIso8601String(),
          'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
          'sync_status': 'pending',
        },
        where: '''
          id = ? AND party_id = ? AND reference_bill_id IS NULL
          AND entry_type IN ('payment_in', 'payment_out', 'expense')
          AND is_deleted = 0
        ''',
        whereArgs: [entryId, partyId],
      );
      if (updated == 0) {
        throw StateError(
          'Only active manual payments or party expenses can be edited.',
        );
      }
    });
  }

  Future<void> deleteManualLedgerEntry({
    required int entryId,
    required int partyId,
  }) async {
    await database.transaction((transaction) async {
      final updated = await transaction.update(
        'ledger_entries',
        {'is_deleted': 1, 'sync_status': 'pending'},
        where: '''
          id = ? AND party_id = ? AND reference_bill_id IS NULL
          AND entry_type IN ('payment_in', 'payment_out', 'expense')
          AND is_deleted = 0
        ''',
        whereArgs: [entryId, partyId],
      );
      if (updated == 0) {
        throw StateError(
          'Only active manual payments or party expenses can be deleted.',
        );
      }
    });
  }

  Future<void> updateProduct({
    required int id,
    required String name,
    required String unit,
    required double defaultPrice,
    String? sku,
    required double stockQuantity,
    required double reorderLevel,
    String? hsnCode,
    double gstRate = 18,
  }) async {
    _validateProductValues(
      name: name,
      unit: unit,
      defaultPrice: defaultPrice,
      stockQuantity: stockQuantity,
      reorderLevel: reorderLevel,
      gstRate: gstRate,
    );
    final updated = await database.update(
      'products',
      {
        'sku': sku,
        'name': name.trim(),
        'unit': unit.trim(),
        'default_price': defaultPrice,
        'hsn_code': hsnCode,
        'gst_rate': gstRate,
        'stock_qty': stockQuantity,
        'reorder_level': reorderLevel,
        'updated_at': _now(),
        'sync_status': 'pending',
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw StateError('Product $id does not exist.');
    }
  }

  Future<ProductDeletionResult> deleteProduct(int id) async {
    return database.transaction((transaction) async {
      final products = await transaction.query(
        'products',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (products.isEmpty) {
        throw StateError('Product $id does not exist.');
      }

      final activeBills = await transaction.rawQuery(
        '''
        SELECT DISTINCT bills.bill_number
        FROM bill_items
        JOIN bills ON bills.id = bill_items.bill_id
        WHERE bill_items.product_id = ?
          AND bill_items.is_deleted = 0
          AND bills.is_deleted = 0
          AND bills.is_active = 1
          AND LOWER(TRIM(bills.status)) NOT IN ('inactive', 'reversed', 'deleted')
        ORDER BY bills.bill_number COLLATE NOCASE
        ''',
        [id],
      );
      if (activeBills.isNotEmpty) {
        return ProductDeletionResult(
          deleted: false,
          activeBillNumbers: activeBills
              .map((bill) => bill['bill_number'] as String)
              .toList(),
        );
      }

      await transaction.delete(
        'customer_prices',
        where: 'product_id = ?',
        whereArgs: [id],
      );
      await transaction.delete(
        'bill_items',
        where: 'product_id = ?',
        whereArgs: [id],
      );
      final deleted = await transaction.delete(
        'products',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (deleted == 0) {
        throw StateError('Product $id does not exist.');
      }
      return const ProductDeletionResult(deleted: true);
    });
  }

  Future<int> createProduct({
    required String name,
    required String unit,
    required double defaultPrice,
    String? sku,
    double stockQuantity = 0,
    double reorderLevel = 0,
    String? hsnCode,
    double gstRate = 18,
  }) async {
    _validateProductValues(
      name: name,
      unit: unit,
      defaultPrice: defaultPrice,
      stockQuantity: stockQuantity,
      reorderLevel: reorderLevel,
      gstRate: gstRate,
    );
    return database.insert('products', {
      'sku': sku,
      'name': name.trim(),
      'unit': unit.trim(),
      'default_price': defaultPrice,
      'hsn_code': hsnCode,
      'gst_rate': gstRate,
      'stock_qty': stockQuantity,
      'reorder_level': reorderLevel,
      'updated_at': _now(),
    });
  }

  Future<int> setCustomerPrice({
    required int partyId,
    required int productId,
    required double customPrice,
  }) async {
    _requireFinite(customPrice, 'customPrice');
    if (customPrice < 0) {
      throw ArgumentError.value(customPrice, 'customPrice');
    }
    final existing = await database.query(
      'customer_prices',
      columns: ['id'],
      where: 'party_id = ? AND product_id = ?',
      whereArgs: [partyId, productId],
      limit: 1,
    );
    final values = {
      'custom_price': customPrice,
      'updated_at': _now(),
      'sync_status': 'pending',
      'is_deleted': 0,
    };
    if (existing.isNotEmpty) {
      final id = existing.first['id'] as int;
      await database.update(
        'customer_prices',
        values,
        where: 'id = ?',
        whereArgs: [id],
      );
      return id;
    }
    return database.insert('customer_prices', {
      'party_id': partyId,
      'product_id': productId,
      ...values,
    });
  }

  Future<double> productPriceForParty({
    required int partyId,
    required int productId,
  }) async {
    final parties = await database.query(
      'parties',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [partyId],
      limit: 1,
    );
    if (parties.isEmpty) {
      throw StateError('Party $partyId does not exist.');
    }
    final products = await database.rawQuery(
      '''
      SELECT COALESCE(customer_prices.custom_price, products.default_price)
        AS price
      FROM products
      LEFT JOIN customer_prices
        ON customer_prices.product_id = products.id
       AND customer_prices.party_id = ?
       AND customer_prices.is_deleted = 0
      WHERE products.id = ?
      ''',
      [partyId, productId],
    );
    if (products.isEmpty) {
      throw StateError('Product $productId does not exist.');
    }
    return (products.first['price'] as num).toDouble();
  }

  Future<SavedBill> saveBill(BillDraft draft) async {
    if (draft.billNumber.trim().isEmpty) {
      throw ArgumentError.value(draft.billNumber, 'billNumber');
    }
    if (draft.lines.isEmpty) {
      throw ArgumentError('A bill must contain at least one line.');
    }
    _requireFinite(draft.paidAmount, 'paidAmount');
    final paidAmount = _roundCurrency(draft.paidAmount);
    if (paidAmount < 0) {
      throw ArgumentError.value(paidAmount, 'paidAmount');
    }

    final totals = BillTotals.calculate(draft.lines);
    final lines = totals.lines;
    final totalAmount = totals.grandTotal;
    if (paidAmount > totalAmount) {
      throw ArgumentError.value(
        paidAmount,
        'paidAmount',
        'Paid amount cannot exceed the bill total.',
      );
    }

    return database.transaction((transaction) async {
      final parties = await transaction.query(
        'parties',
        columns: ['id'],
        where: 'id = ? AND is_active = 1',
        whereArgs: [draft.partyId],
        limit: 1,
      );
      if (parties.isEmpty) {
        throw StateError('Party ${draft.partyId} is not active.');
      }
      await _ensureBillNumberAvailable(transaction, draft.billNumber.trim());
      var hasNegativeStock = false;
      for (final preparedLine in lines) {
        final line = preparedLine.line;
        final products = await transaction.query(
          'products',
          columns: ['stock_qty'],
          where: 'id = ?',
          whereArgs: [line.productId],
          limit: 1,
        );
        if (products.isEmpty) {
          throw StateError('Product ${line.productId} does not exist.');
        }
        final currentStock = (products.first['stock_qty'] as num).toDouble();
        final change = draft.type == BillType.purchase
            ? line.quantity
            : -line.quantity;
        if (currentStock + change < 0) {
          hasNegativeStock = true;
        }
        await transaction.rawUpdate(
          "UPDATE products SET stock_qty = stock_qty + ?, updated_at = ?, "
          "sync_status = 'pending' "
          'WHERE id = ?',
          [change, _now(), line.productId],
        );
      }

      final status = _billStatus(paidAmount, totalAmount);
      final billId = await transaction.insert('bills', {
        'bill_number': draft.billNumber.trim(),
        'bill_type': draft.type.name,
        'party_id': draft.partyId,
        'bill_date': draft.billDate.toUtc().toIso8601String(),
        'total_amount': totalAmount,
        'paid_amount': paidAmount,
        'status': status,
        'pdf_path': draft.pdfPath,
        'delivery_note': draft.deliveryNote,
        'payment_terms': draft.paymentTerms,
        'supplier_ref': draft.supplierRef,
        'other_ref': draft.otherRef,
        'buyer_order_no': draft.buyerOrderNo,
        'buyer_order_date': _optionalDate(draft.buyerOrderDate),
        'despatch_doc_no': draft.despatchDocNo,
        'delivery_note_date': _optionalDate(draft.deliveryNoteDate),
        'despatched_through': draft.despatchedThrough,
        'destination': draft.destination,
        'terms_of_delivery': draft.termsOfDelivery,
        'subtotal': totals.subtotal,
        'cgst_amount': totals.cgstAmount,
        'sgst_amount': totals.sgstAmount,
        'round_off': totals.roundOff,
        'total_qty': totals.totalQuantity,
        'updated_at': _now(),
      });

      for (final preparedLine in lines) {
        await transaction.insert('bill_items', {
          'bill_id': billId,
          'product_id': preparedLine.line.productId,
          'qty': preparedLine.line.quantity,
          'unit_price': preparedLine.line.unitPrice,
          'line_total': preparedLine.taxableValue,
          'hsn_code': preparedLine.line.hsnCode,
          'gst_rate': preparedLine.line.gstRate,
          'disc_pct': preparedLine.line.discPct,
        });
      }

      await _insertLedgerEntry(
        transaction,
        partyId: draft.partyId,
        entryType: draft.type == BillType.purchase
            ? LedgerEntryType.payablePurchase
            : LedgerEntryType.receivableSale,
        amount: totalAmount,
        billId: billId,
        notes: '${draft.type.name} ${draft.billNumber.trim()}',
      );
      if (paidAmount > 0) {
        await _insertLedgerEntry(
          transaction,
          partyId: draft.partyId,
          entryType: draft.type == BillType.purchase
              ? LedgerEntryType.paymentOut
              : LedgerEntryType.paymentIn,
          amount: paidAmount,
          billId: billId,
          notes: 'Payment for ${draft.billNumber.trim()}',
        );
      }

      return SavedBill(
        id: billId,
        totalAmount: totalAmount,
        status: status,
        hasNegativeStock: hasNegativeStock,
      );
    });
  }

  Future<List<BillRecord>> listBills() async {
    final rows = await database.rawQuery('''
      SELECT
        bills.id,
        bills.bill_number,
        bills.bill_type,
        bills.party_id,
        parties.name AS party_name,
        parties.phone AS party_phone,
        bills.bill_date,
        bills.total_amount,
        bills.paid_amount,
        bills.status,
        bills.is_active,
        bills.pdf_path,
        bills.delivery_note,
        bills.payment_terms,
        bills.supplier_ref,
        bills.other_ref,
        bills.buyer_order_no,
        bills.buyer_order_date,
        bills.despatch_doc_no,
        bills.delivery_note_date,
        bills.despatched_through,
        bills.destination,
        bills.terms_of_delivery,
        bills.subtotal,
        bills.cgst_amount,
        bills.sgst_amount,
        bills.round_off,
        bills.total_qty,
        parties.address_line1 AS party_address_line1,
        parties.address_line2 AS party_address_line2,
        parties.state_name AS party_state_name,
        parties.state_code AS party_state_code,
        parties.gstin AS party_gstin,
        parties.udyam_no AS party_udyam_no
      FROM bills
      JOIN parties ON parties.id = bills.party_id
      WHERE bills.is_deleted = 0
      ORDER BY bills.bill_date DESC, bills.id DESC
    ''');
    final bills = <BillRecord>[];
    for (final row in rows) {
      bills.add(await _billRecordFromRow(row));
    }
    return bills;
  }

  Future<BillRecord> billDetails(int billId) async {
    final rows = await database.rawQuery(
      '''
      SELECT
        bills.id,
        bills.bill_number,
        bills.bill_type,
        bills.party_id,
        parties.name AS party_name,
        parties.phone AS party_phone,
        bills.bill_date,
        bills.total_amount,
        bills.paid_amount,
        bills.status,
        bills.is_active,
        bills.pdf_path,
        bills.delivery_note,
        bills.payment_terms,
        bills.supplier_ref,
        bills.other_ref,
        bills.buyer_order_no,
        bills.buyer_order_date,
        bills.despatch_doc_no,
        bills.delivery_note_date,
        bills.despatched_through,
        bills.destination,
        bills.terms_of_delivery,
        bills.subtotal,
        bills.cgst_amount,
        bills.sgst_amount,
        bills.round_off,
        bills.total_qty,
        parties.address_line1 AS party_address_line1,
        parties.address_line2 AS party_address_line2,
        parties.state_name AS party_state_name,
        parties.state_code AS party_state_code,
        parties.gstin AS party_gstin,
        parties.udyam_no AS party_udyam_no
      FROM bills
      JOIN parties ON parties.id = bills.party_id
      WHERE bills.id = ? AND bills.is_deleted = 0
      LIMIT 1
      ''',
      [billId],
    );
    if (rows.isEmpty) {
      throw StateError('Bill $billId does not exist.');
    }
    return _billRecordFromRow(rows.single);
  }

  Future<void> markBillPaid(
    int billId,
    DateTime paymentDate,
    String mode,
  ) async {
    await database.transaction((transaction) async {
      final bill = await _activeBill(transaction, billId);
      final total = (bill['total_amount'] as num).toDouble();
      final paid = (bill['paid_amount'] as num).toDouble();
      final remaining = _roundCurrency(total - paid);
      if (remaining > 0) {
        await _insertBillPayment(
          transaction,
          bill: bill,
          amount: remaining,
          paymentDate: paymentDate,
          mode: mode,
        );
      }
      await transaction.update(
        'bills',
        {
          'paid_amount': total,
          'status': 'paid',
          'updated_at': _now(),
          'sync_status': 'pending',
        },
        where: 'id = ?',
        whereArgs: [billId],
      );
    });
  }

  Future<void> markBillUnpaid(int billId) async {
    await database.transaction((transaction) async {
      await _activeBill(transaction, billId);
      await transaction.update(
        'ledger_entries',
        {'is_deleted': 1, 'sync_status': 'pending'},
        where:
            'reference_bill_id = ? AND entry_type IN (?, ?) AND is_deleted = 0',
        whereArgs: [billId, 'payment_in', 'payment_out'],
      );
      await transaction.update(
        'bills',
        {
          'paid_amount': 0,
          'status': 'unpaid',
          'updated_at': _now(),
          'sync_status': 'pending',
        },
        where: 'id = ?',
        whereArgs: [billId],
      );
    });
  }

  Future<void> recordBillPayment({
    required int billId,
    required double amount,
    required DateTime paymentDate,
    required String mode,
  }) async {
    _requireFinite(amount, 'amount');
    final roundedAmount = _roundCurrency(amount);
    if (roundedAmount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Payment must be positive.');
    }
    await database.transaction((transaction) async {
      final bill = await _activeBill(transaction, billId);
      final total = (bill['total_amount'] as num).toDouble();
      final paid = (bill['paid_amount'] as num).toDouble();
      if (roundedAmount > total - paid) {
        throw ArgumentError.value(
          amount,
          'amount',
          'Payment cannot exceed the remaining balance.',
        );
      }
      final newPaid = _roundCurrency(paid + roundedAmount);
      await _insertBillPayment(
        transaction,
        bill: bill,
        amount: roundedAmount,
        paymentDate: paymentDate,
        mode: mode,
      );
      await transaction.update(
        'bills',
        {
          'paid_amount': newPaid,
          'status': _billStatus(newPaid, total),
          'updated_at': _now(),
          'sync_status': 'pending',
        },
        where: 'id = ?',
        whereArgs: [billId],
      );
    });
  }

  Future<SavedBill> updateBill({
    required int billId,
    required String billNumber,
    required DateTime billDate,
    required int partyId,
    required List<BillLine> lines,
  }) async {
    if (billNumber.trim().isEmpty) {
      throw ArgumentError.value(billNumber, 'billNumber');
    }
    if (lines.isEmpty) {
      throw ArgumentError('A bill must contain at least one line.');
    }
    final totals = BillTotals.calculate(lines);
    final preparedLines = totals.lines;
    final totalAmount = totals.grandTotal;

    return database.transaction((transaction) async {
      final bill = await _activeBill(transaction, billId);
      await _ensureBillNumberAvailable(
        transaction,
        billNumber.trim(),
        excludingBillId: billId,
      );
      final paidAmount = (bill['paid_amount'] as num).toDouble();
      if (paidAmount > totalAmount) {
        throw ArgumentError.value(
          totalAmount,
          'totalAmount',
          'The edited total cannot be less than the amount already paid.',
        );
      }
      final parties = await transaction.query(
        'parties',
        columns: ['id'],
        where: 'id = ? AND is_active = 1',
        whereArgs: [partyId],
        limit: 1,
      );
      if (parties.isEmpty) {
        throw StateError('Party $partyId is not active.');
      }

      final type = bill['bill_type'] as String;
      final stockDeltas = <int, double>{};
      final previousItems = await transaction.query(
        'bill_items',
        columns: ['product_id', 'qty'],
        where: 'bill_id = ? AND is_deleted = 0',
        whereArgs: [billId],
      );
      for (final item in previousItems) {
        final productId = item['product_id'] as int;
        final quantity = (item['qty'] as num).toDouble();
        final direction = type == 'purchase' ? 1 : -1;
        stockDeltas.update(
          productId,
          (delta) => delta - quantity * direction,
          ifAbsent: () => -quantity * direction,
        );
      }
      for (final preparedLine in preparedLines) {
        final line = preparedLine.line;
        final products = await transaction.query(
          'products',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [line.productId],
          limit: 1,
        );
        if (products.isEmpty) {
          throw StateError('Product ${line.productId} does not exist.');
        }
        final direction = type == 'purchase' ? 1 : -1;
        stockDeltas.update(
          line.productId,
          (delta) => delta + line.quantity * direction,
          ifAbsent: () => line.quantity * direction,
        );
      }

      var hasNegativeStock = false;
      for (final entry in stockDeltas.entries) {
        final products = await transaction.query(
          'products',
          columns: ['stock_qty'],
          where: 'id = ?',
          whereArgs: [entry.key],
          limit: 1,
        );
        if (products.isEmpty) {
          throw StateError('Product ${entry.key} does not exist.');
        }
        final resultingStock =
            (products.single['stock_qty'] as num).toDouble() + entry.value;
        if (resultingStock < 0) {
          hasNegativeStock = true;
        }
        await transaction.rawUpdate(
          "UPDATE products SET stock_qty = stock_qty + ?, updated_at = ?, "
          "sync_status = 'pending' WHERE id = ?",
          [entry.value, _now(), entry.key],
        );
      }

      await transaction.update(
        'bill_items',
        {'is_deleted': 1},
        where: 'bill_id = ? AND is_deleted = 0',
        whereArgs: [billId],
      );
      for (final preparedLine in preparedLines) {
        await transaction.insert('bill_items', {
          'bill_id': billId,
          'product_id': preparedLine.line.productId,
          'qty': preparedLine.line.quantity,
          'unit_price': preparedLine.line.unitPrice,
          'line_total': preparedLine.taxableValue,
          'hsn_code': preparedLine.line.hsnCode,
          'gst_rate': preparedLine.line.gstRate,
          'disc_pct': preparedLine.line.discPct,
        });
      }
      await transaction.update(
        'ledger_entries',
        {'is_deleted': 1, 'sync_status': 'pending'},
        where:
            'reference_bill_id = ? AND entry_type IN (?, ?) AND is_deleted = 0',
        whereArgs: [
          billId,
          type == 'purchase' ? 'payable_purchase' : 'receivable_sale',
          type == 'purchase' ? 'receivable_sale' : 'payable_purchase',
        ],
      );
      await transaction.update(
        'ledger_entries',
        {'party_id': partyId, 'sync_status': 'pending'},
        where: 'reference_bill_id = ? AND is_deleted = 0',
        whereArgs: [billId],
      );
      final status = _billStatus(paidAmount, totalAmount);
      await transaction.update(
        'bills',
        {
          'bill_number': billNumber.trim(),
          'bill_date': billDate.toUtc().toIso8601String(),
          'party_id': partyId,
          'total_amount': totalAmount,
          'subtotal': totals.subtotal,
          'cgst_amount': totals.cgstAmount,
          'sgst_amount': totals.sgstAmount,
          'round_off': totals.roundOff,
          'total_qty': totals.totalQuantity,
          'status': status,
          'pdf_path': null,
          'updated_at': _now(),
          'sync_status': 'pending',
        },
        where: 'id = ?',
        whereArgs: [billId],
      );
      await _insertLedgerEntry(
        transaction,
        partyId: partyId,
        entryType: type == 'purchase'
            ? LedgerEntryType.payablePurchase
            : LedgerEntryType.receivableSale,
        amount: totalAmount,
        billId: billId,
        notes: '$type ${billNumber.trim()}',
      );
      return SavedBill(
        id: billId,
        totalAmount: totalAmount,
        status: status,
        hasNegativeStock: hasNegativeStock,
      );
    });
  }

  Future<BillDeletionResult> deleteBillAndReverse(int billId) {
    return database.transaction((transaction) async {
      final bill = await _activeBill(transaction, billId);
      final type = bill['bill_type'] as String;
      final total = (bill['total_amount'] as num).toDouble();
      final paid = (bill['paid_amount'] as num).toDouble();
      final items = await transaction.query(
        'bill_items',
        columns: ['product_id', 'qty'],
        where: 'bill_id = ? AND is_deleted = 0',
        whereArgs: [billId],
      );
      var hadNegativeStock = false;
      for (final item in items) {
        final productId = item['product_id'] as int;
        final quantity = (item['qty'] as num).toDouble();
        final products = await transaction.query(
          'products',
          columns: ['stock_qty'],
          where: 'id = ?',
          whereArgs: [productId],
          limit: 1,
        );
        if (products.isEmpty) {
          throw StateError('Product $productId does not exist.');
        }
        final currentStock = (products.single['stock_qty'] as num).toDouble();
        final reversal = type == 'purchase' ? -quantity : quantity;
        if (currentStock + reversal < 0) {
          hadNegativeStock = true;
        }
        await transaction.rawUpdate(
          "UPDATE products SET stock_qty = stock_qty + ?, updated_at = ?, "
          "sync_status = 'pending' WHERE id = ?",
          [reversal, _now(), productId],
        );
      }
      await transaction.update(
        'bill_items',
        {'is_deleted': 1},
        where: 'bill_id = ?',
        whereArgs: [billId],
      );
      await transaction.update(
        'ledger_entries',
        {'is_deleted': 1, 'sync_status': 'pending'},
        where: 'reference_bill_id = ?',
        whereArgs: [billId],
      );
      await transaction.update(
        'bills',
        {
          'is_deleted': 1,
          'status': 'deleted',
          'updated_at': _now(),
          'sync_status': 'pending',
        },
        where: 'id = ?',
        whereArgs: [billId],
      );
      return BillDeletionResult(
        hadNegativeStock: hadNegativeStock,
        balanceReversed: _roundCurrency(total - paid),
      );
    });
  }

  Future<PartyBalance> partyBalance(int partyId) async {
    final parties = await database.query(
      'parties',
      columns: ['opening_balance'],
      where: 'id = ?',
      whereArgs: [partyId],
      limit: 1,
    );
    if (parties.isEmpty) {
      throw StateError('Party $partyId does not exist.');
    }
    final openingBalance = (parties.first['opening_balance'] as num).toDouble();
    final entries = await database.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE
          WHEN entry_type = 'receivable_sale' THEN amount
          WHEN entry_type = 'payment_in' THEN -amount
          ELSE 0
        END), 0) AS receivable_delta,
        COALESCE(SUM(CASE
          WHEN entry_type = 'payable_purchase' THEN amount
          WHEN entry_type = 'payment_out' THEN -amount
          ELSE 0
        END), 0) AS payable_delta
      FROM ledger_entries
      WHERE party_id = ? AND is_deleted = 0
      ''',
      [partyId],
    );
    final entry = entries.single;
    final receivableDelta = (entry['receivable_delta'] as num).toDouble();
    final payableDelta = (entry['payable_delta'] as num).toDouble();
    return PartyBalance(
      receivableBalance:
          (openingBalance > 0 ? openingBalance : 0) + receivableDelta,
      payableBalance: (openingBalance < 0 ? -openingBalance : 0) + payableDelta,
    );
  }

  Future<int> recordExpense({
    required double amount,
    required String notes,
    int? partyId,
  }) async {
    _requireFinite(amount, 'amount');
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Expense must be positive.');
    }
    final roundedAmount = _roundCurrency(amount);
    if (roundedAmount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Expense must be positive.');
    }
    return database.insert('ledger_entries', {
      'party_id': partyId,
      'entry_type': LedgerEntryType.expense.databaseValue,
      'amount': roundedAmount,
      'notes': notes,
      'created_at': _now(),
    });
  }

  Future<List<ExpenseRecord>> listExpenses({int limit = 100}) async {
    if (limit <= 0) {
      throw ArgumentError.value(limit, 'limit', 'Limit must be positive.');
    }
    final rows = await database.query(
      'ledger_entries',
      columns: ['id', 'amount', 'notes', 'created_at'],
      where: "entry_type = 'expense' AND is_deleted = 0",
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows
        .map(
          (row) => ExpenseRecord(
            id: row['id'] as int,
            amount: (row['amount'] as num).toDouble(),
            notes: row['notes'] as String?,
            createdAt: DateTime.parse(row['created_at'] as String),
          ),
        )
        .toList();
  }

  Future<int> recordPaymentIn({
    required int partyId,
    required double amount,
    String? notes,
  }) {
    return _recordPayment(
      partyId: partyId,
      amount: amount,
      notes: notes,
      entryType: LedgerEntryType.paymentIn,
    );
  }

  Future<int> recordPaymentOut({
    required int partyId,
    required double amount,
    String? notes,
  }) {
    return _recordPayment(
      partyId: partyId,
      amount: amount,
      notes: notes,
      entryType: LedgerEntryType.paymentOut,
    );
  }

  Future<int> _recordPayment({
    required int partyId,
    required double amount,
    required LedgerEntryType entryType,
    String? notes,
  }) async {
    _requireFinite(amount, 'amount');
    final roundedAmount = _roundCurrency(amount);
    if (roundedAmount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Payment must be positive.');
    }
    return database.insert('ledger_entries', {
      'party_id': partyId,
      'entry_type': entryType.databaseValue,
      'amount': roundedAmount,
      'notes': notes,
      'created_at': _now(),
    });
  }

  Future<void> _insertLedgerEntry(
    Transaction transaction, {
    required int partyId,
    required LedgerEntryType entryType,
    required double amount,
    required int billId,
    required String notes,
  }) async {
    await transaction.insert('ledger_entries', {
      'party_id': partyId,
      'entry_type': entryType.databaseValue,
      'amount': amount,
      'reference_bill_id': billId,
      'notes': notes,
      'created_at': _now(),
    });
  }

  Future<BillRecord> _billRecordFromRow(Map<String, Object?> row) async {
    final billId = row['id'] as int;
    final itemRows = await database.rawQuery(
      '''
      SELECT
        bill_items.product_id,
        products.name AS product_name,
        products.sku,
        products.unit,
        bill_items.qty,
        bill_items.unit_price,
        bill_items.line_total,
        bill_items.hsn_code,
        bill_items.gst_rate,
        bill_items.disc_pct,
        products.stock_qty
      FROM bill_items
      JOIN products ON products.id = bill_items.product_id
      WHERE bill_items.bill_id = ? AND bill_items.is_deleted = 0
      ORDER BY bill_items.id
      ''',
      [billId],
    );
    return BillRecord(
      id: billId,
      billNumber: row['bill_number'] as String,
      type: BillType.values.byName(row['bill_type'] as String),
      partyId: row['party_id'] as int,
      partyName: row['party_name'] as String,
      partyPhone: row['party_phone'] as String?,
      billDate: DateTime.parse(row['bill_date'] as String),
      totalAmount: (row['total_amount'] as num).toDouble(),
      paidAmount: (row['paid_amount'] as num).toDouble(),
      status: row['status'] as String,
      isActive: (row['is_active'] as int) == 1,
      pdfPath: row['pdf_path'] as String?,
      deliveryNote: row['delivery_note'] as String?,
      paymentTerms: row['payment_terms'] as String?,
      supplierRef: row['supplier_ref'] as String?,
      otherRef: row['other_ref'] as String?,
      buyerOrderNo: row['buyer_order_no'] as String?,
      buyerOrderDate: row['buyer_order_date'] as String?,
      despatchDocNo: row['despatch_doc_no'] as String?,
      deliveryNoteDate: row['delivery_note_date'] as String?,
      despatchedThrough: row['despatched_through'] as String?,
      destination: row['destination'] as String?,
      termsOfDelivery: row['terms_of_delivery'] as String?,
      subtotal: (row['subtotal'] as num).toDouble(),
      cgstAmount: (row['cgst_amount'] as num).toDouble(),
      sgstAmount: (row['sgst_amount'] as num).toDouble(),
      roundOff: (row['round_off'] as num).toDouble(),
      totalQuantity: (row['total_qty'] as num).toDouble(),
      partyAddressLine1: row['party_address_line1'] as String?,
      partyAddressLine2: row['party_address_line2'] as String?,
      partyStateName: row['party_state_name'] as String?,
      partyStateCode: row['party_state_code'] as String?,
      partyGstin: row['party_gstin'] as String?,
      partyUdyamNo: row['party_udyam_no'] as String?,
      lines: itemRows
          .map(
            (item) => BillItemRecord(
              productId: item['product_id'] as int,
              productName: item['product_name'] as String,
              sku: item['sku'] as String?,
              unit: item['unit'] as String,
              quantity: (item['qty'] as num).toDouble(),
              unitPrice: (item['unit_price'] as num).toDouble(),
              lineTotal: (item['line_total'] as num).toDouble(),
              currentStock: (item['stock_qty'] as num).toDouble(),
              hsnCode: item['hsn_code'] as String?,
              gstRate: (item['gst_rate'] as num).toDouble(),
              discPct: (item['disc_pct'] as num).toDouble(),
            ),
          )
          .toList(),
    );
  }

  static String? _optionalDate(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    final parsed =
        DateTime.tryParse(trimmed) ??
        DateFormat('dd-MMM-yy', 'en').tryParseStrict(trimmed);
    if (parsed == null) {
      throw ArgumentError.value(value, 'date', 'Use YYYY-MM-DD or DD-MMM-YY.');
    }
    return DateFormat('yyyy-MM-dd').format(parsed);
  }

  Future<Map<String, Object?>> _activeBill(
    Transaction transaction,
    int billId,
  ) async {
    final rows = await transaction.query(
      'bills',
      where: 'id = ? AND is_deleted = 0 AND is_active = 1',
      whereArgs: [billId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Bill $billId does not exist.');
    }

    return rows.single;
  }

  Future<void> _ensureBillNumberAvailable(
    Transaction transaction,
    String billNumber, {
    int? excludingBillId,
  }) async {
    final where = excludingBillId == null
        ? 'bill_number = ? AND is_deleted = 0'
        : 'bill_number = ? AND is_deleted = 0 AND id != ?';
    final whereArgs = excludingBillId == null
        ? <Object?>[billNumber]
        : <Object?>[billNumber, excludingBillId];
    final matches = await transaction.query(
      'bills',
      columns: ['id'],
      where: where,
      whereArgs: whereArgs,
      limit: 1,
    );
    if (matches.isNotEmpty) {
      throw StateError('Invoice number "$billNumber" is already in use.');
    }
  }

  Future<void> _insertBillPayment(
    Transaction transaction, {
    required Map<String, Object?> bill,
    required double amount,
    required DateTime paymentDate,
    required String mode,
  }) async {
    await transaction.insert('ledger_entries', {
      'party_id': bill['party_id'],
      'entry_type': bill['bill_type'] == 'purchase'
          ? 'payment_out'
          : 'payment_in',
      'amount': amount,
      'reference_bill_id': bill['id'],
      'notes': 'Payment for ${bill['bill_number']} · ${mode.trim()}',
      'created_at': paymentDate.toUtc().toIso8601String(),
      'sync_status': 'pending',
    });
  }

  static String _billStatus(double paidAmount, double totalAmount) {
    if (paidAmount >= totalAmount) {
      return 'paid';
    }
    return paidAmount > 0 ? 'partially_paid' : 'unpaid';
  }

  static void _validateProductValues({
    required String name,
    required String unit,
    required double defaultPrice,
    required double stockQuantity,
    required double reorderLevel,
    required double gstRate,
  }) {
    _requireFinite(defaultPrice, 'defaultPrice');
    _requireFinite(stockQuantity, 'stockQuantity');
    _requireFinite(reorderLevel, 'reorderLevel');
    _requireFinite(gstRate, 'gstRate');
    if (name.trim().isEmpty || unit.trim().isEmpty) {
      throw ArgumentError('Product name and unit are required.');
    }
    if (defaultPrice < 0 || reorderLevel < 0 || gstRate < 0 || gstRate > 100) {
      throw ArgumentError(
        'Prices and reorder level must be nonnegative and GST rate must be '
        'between 0 and 100.',
      );
    }
  }

  static void _requireFinite(double value, String name) {
    if (!value.isFinite) {
      throw ArgumentError.value(value, name, 'Must be finite.');
    }
  }

  static String _now() => DateTime.now().toUtc().toIso8601String();

  static ArchiveRetentionSettings _archiveRetentionSettingsFrom(
    Map<String, String> values,
  ) {
    final enabledValue = values['archive_auto_purge_enabled'] ?? 'false';
    final autoPurgeEnabled = switch (enabledValue) {
      'true' || '1' => true,
      'false' || '0' => false,
      _ => throw FormatException(
        'Invalid archive_auto_purge_enabled value: $enabledValue.',
      ),
    };
    final unit = values['archive_retention_unit'] ?? 'never';
    if (!const {'never', 'days', 'months', 'years'}.contains(unit)) {
      throw FormatException('Invalid archive_retention_unit value: $unit.');
    }
    final valueText = values['archive_retention_value'] ?? '1';
    final retentionValue = int.tryParse(valueText);
    if (retentionValue == null || retentionValue < 1) {
      throw FormatException('Invalid archive_retention_value: $valueText.');
    }
    final lastPurgeText = values['last_archive_purge_at'];
    final lastPurgeAt = lastPurgeText == null
        ? null
        : DateTime.tryParse(lastPurgeText);
    if (lastPurgeText != null && lastPurgeAt == null) {
      throw FormatException(
        'Invalid last_archive_purge_at value: $lastPurgeText.',
      );
    }
    return ArchiveRetentionSettings(
      autoPurgeEnabled: autoPurgeEnabled,
      retentionUnit: unit,
      retentionValue: retentionValue,
      lastArchivePurgeAt: lastPurgeAt,
    );
  }

  static DateTime _archiveCutoffDate(DateTime now, String unit, int value) {
    final today = DateTime(now.year, now.month, now.day);
    switch (unit) {
      case 'days':
        return today.subtract(Duration(days: value));
      case 'months':
        return _subtractCalendarMonths(today, value);
      case 'years':
        return _subtractCalendarMonths(today, value * 12);
      case 'never':
        return today;
      default:
        throw ArgumentError.value(unit, 'unit');
    }
  }

  static DateTime _subtractCalendarMonths(DateTime date, int months) {
    final monthIndex = date.year * 12 + date.month - 1 - months;
    final year = monthIndex ~/ 12;
    final month = monthIndex % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, date.day.clamp(1, lastDay));
  }
}

extension on LedgerEntryType {
  String get databaseValue => switch (this) {
    LedgerEntryType.receivableSale => 'receivable_sale',
    LedgerEntryType.payablePurchase => 'payable_purchase',
    LedgerEntryType.paymentIn => 'payment_in',
    LedgerEntryType.paymentOut => 'payment_out',
    LedgerEntryType.expense => 'expense',
  };
}
