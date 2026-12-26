import 'package:sqflite/sqflite.dart';

enum PartyType { customer, supplier, both }

enum BillType { purchase, order }

enum LedgerEntryType {
  receivableSale,
  payablePurchase,
  paymentIn,
  paymentOut,
  expense,
}

class BillLine {
  const BillLine({
    required this.productId,
    required this.quantity,
    required this.unitPrice,
  });

  final int productId;
  final double quantity;
  final double unitPrice;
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
  });

  final String billNumber;
  final BillType type;
  final int partyId;
  final DateTime billDate;
  final List<BillLine> lines;
  final double paidAmount;
  final String? pdfPath;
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
  });

  final int id;
  final String name;
  final String? phone;
  final PartyType type;
  final double balance;
}

class LedgerActivity {
  const LedgerActivity({
    required this.entryType,
    required this.amount,
    required this.createdAt,
    required this.runningBalance,
    this.billNumber,
    this.billType,
    this.notes,
  });

  final String entryType;
  final double amount;
  final DateTime createdAt;
  final double runningBalance;
  final String? billNumber;
  final String? billType;
  final String? notes;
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
  });

  final int id;
  final String? sku;
  final String name;
  final String unit;
  final double stockQuantity;
  final double reorderLevel;
  final double defaultPrice;

  bool get isLowStock => stockQuantity <= reorderLevel;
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

class LedgerRepository {
  const LedgerRepository(this.database);

  final Database database;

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
          ),
        )
        .toList();
  }

  Future<List<CustomerOption>> listCustomers() async {
    final rows = await database.query(
      'parties',
      columns: ['id', 'name'],
      where: "type IN ('customer', 'both')",
      orderBy: 'name COLLATE NOCASE',
    );
    return rows
        .map(
          (row) =>
              CustomerOption(id: row['id'] as int, name: row['name'] as String),
        )
        .toList();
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
        parties.opening_balance + COALESCE(SUM(CASE
          WHEN ledger_entries.entry_type IN ('receivable_sale', 'payment_out')
            THEN ledger_entries.amount
          WHEN ledger_entries.entry_type IN ('payable_purchase', 'payment_in')
            THEN -ledger_entries.amount
          ELSE 0
        END), 0) AS balance
      FROM parties
      LEFT JOIN ledger_entries ON ledger_entries.party_id = parties.id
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
        ledger_entries.entry_type,
        ledger_entries.amount,
        ledger_entries.created_at,
        ledger_entries.notes,
        bills.bill_number,
        bills.bill_type
      FROM ledger_entries
      LEFT JOIN bills ON bills.id = ledger_entries.reference_bill_id
      WHERE ledger_entries.party_id = ?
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
        entryType: entryType,
        amount: amount,
        createdAt: DateTime.parse(row['created_at'] as String),
        runningBalance: runningBalance,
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
    double openingBalance = 0,
  }) {
    _requireFinite(openingBalance, 'openingBalance');
    return database.insert('parties', {
      'name': name,
      'phone': phone,
      'type': type.name,
      'opening_balance': openingBalance,
      'updated_at': _now(),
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
  }) async {
    _validateProductValues(
      name: name,
      unit: unit,
      defaultPrice: defaultPrice,
      stockQuantity: stockQuantity,
      reorderLevel: reorderLevel,
    );
    final updated = await database.update(
      'products',
      {
        'sku': sku,
        'name': name.trim(),
        'unit': unit.trim(),
        'default_price': defaultPrice,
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

  Future<int> createProduct({
    required String name,
    required String unit,
    required double defaultPrice,
    String? sku,
    double stockQuantity = 0,
    double reorderLevel = 0,
  }) async {
    _validateProductValues(
      name: name,
      unit: unit,
      defaultPrice: defaultPrice,
      stockQuantity: stockQuantity,
      reorderLevel: reorderLevel,
    );
    return database.insert('products', {
      'sku': sku,
      'name': name.trim(),
      'unit': unit.trim(),
      'default_price': defaultPrice,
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

    final lines = <_PreparedLine>[];
    var totalAmount = 0.0;
    for (final line in draft.lines) {
      _requireFinite(line.quantity, 'quantity');
      _requireFinite(line.unitPrice, 'unitPrice');
      if (line.quantity <= 0 || line.unitPrice < 0) {
        throw ArgumentError('Quantity must be positive and price nonnegative.');
      }
      final lineTotal = _roundCurrency(line.quantity * line.unitPrice);
      lines.add(_PreparedLine(line: line, lineTotal: lineTotal));
      totalAmount += lineTotal;
    }
    totalAmount = _roundCurrency(totalAmount);
    if (paidAmount > totalAmount) {
      throw ArgumentError.value(
        paidAmount,
        'paidAmount',
        'Paid amount cannot exceed the bill total.',
      );
    }

    return database.transaction((transaction) async {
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

      final status = paidAmount == totalAmount
          ? 'paid'
          : paidAmount > 0
          ? 'partially_paid'
          : 'unpaid';
      final billId = await transaction.insert('bills', {
        'bill_number': draft.billNumber.trim(),
        'bill_type': draft.type.name,
        'party_id': draft.partyId,
        'bill_date': draft.billDate.toUtc().toIso8601String(),
        'total_amount': totalAmount,
        'paid_amount': paidAmount,
        'status': status,
        'pdf_path': draft.pdfPath,
        'updated_at': _now(),
      });

      for (final preparedLine in lines) {
        await transaction.insert('bill_items', {
          'bill_id': billId,
          'product_id': preparedLine.line.productId,
          'qty': preparedLine.line.quantity,
          'unit_price': preparedLine.line.unitPrice,
          'line_total': preparedLine.lineTotal,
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
      WHERE party_id = ?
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
      where: "entry_type = 'expense'",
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

  static void _validateProductValues({
    required String name,
    required String unit,
    required double defaultPrice,
    required double stockQuantity,
    required double reorderLevel,
  }) {
    _requireFinite(defaultPrice, 'defaultPrice');
    _requireFinite(stockQuantity, 'stockQuantity');
    _requireFinite(reorderLevel, 'reorderLevel');
    if (name.trim().isEmpty || unit.trim().isEmpty) {
      throw ArgumentError('Product name and unit are required.');
    }
    if (defaultPrice < 0 || reorderLevel < 0) {
      throw ArgumentError('Prices and reorder level must not be negative.');
    }
  }

  static void _requireFinite(double value, String name) {
    if (!value.isFinite) {
      throw ArgumentError.value(value, name, 'Must be finite.');
    }
  }

  static double _roundCurrency(double value) {
    return (value * 100).roundToDouble() / 100;
  }

  static String _now() => DateTime.now().toUtc().toIso8601String();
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

class _PreparedLine {
  const _PreparedLine({required this.line, required this.lineTotal});

  final BillLine line;
  final double lineTotal;
}
