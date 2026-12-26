import 'package:credit_ledger_app/core/database/app_database.dart';
import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  late Database database;
  late LedgerRepository repository;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: AppDatabase.onConfigure,
        onCreate: AppDatabase.onCreate,
      ),
    );
    repository = LedgerRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('creates the exact requested table columns', () async {
    const expectedColumns = {
      'parties': [
        'id',
        'name',
        'phone',
        'type',
        'opening_balance',
        'updated_at',
        'sync_status',
      ],
      'products': [
        'id',
        'sku',
        'name',
        'unit',
        'default_price',
        'stock_qty',
        'reorder_level',
        'updated_at',
        'sync_status',
      ],
      'customer_prices': [
        'id',
        'party_id',
        'product_id',
        'custom_price',
        'updated_at',
        'sync_status',
      ],
      'bills': [
        'id',
        'bill_number',
        'bill_type',
        'party_id',
        'bill_date',
        'total_amount',
        'paid_amount',
        'status',
        'pdf_path',
        'updated_at',
        'sync_status',
      ],
      'bill_items': [
        'id',
        'bill_id',
        'product_id',
        'qty',
        'unit_price',
        'line_total',
      ],
      'ledger_entries': [
        'id',
        'party_id',
        'entry_type',
        'amount',
        'reference_bill_id',
        'notes',
        'created_at',
        'sync_status',
      ],
    };
    for (final table in expectedColumns.entries) {
      final columns = await database.rawQuery(
        'PRAGMA table_info(${table.key})',
      );
      expect(
        columns.map((column) => column['name']).toList(),
        table.value,
        reason: table.key,
      );
    }
    expect(
      await database.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name IN ('sync_metadata', 'sync_id_map')",
      ),
      hasLength(2),
    );
  });

  test('product edits and customer price overrides persist', () async {
    final customerId = await repository.createParty(
      name: 'Customer',
      type: PartyType.customer,
    );
    final supplierId = await repository.createParty(
      name: 'Supplier',
      type: PartyType.supplier,
    );
    final productId = await repository.createProduct(
      name: 'Widget',
      sku: 'W-1',
      unit: 'each',
      defaultPrice: 15,
      stockQuantity: 2,
      reorderLevel: 3,
    );

    expect((await repository.listCustomers()).map((item) => item.id), [
      customerId,
    ]);
    final created = (await repository.listProducts()).single;
    expect(created.isLowStock, isTrue);
    expect(created.sku, 'W-1');

    await repository.updateProduct(
      id: productId,
      name: 'Widget Plus',
      sku: 'W-2',
      unit: 'box',
      defaultPrice: 20,
      stockQuantity: 12,
      reorderLevel: 4,
    );
    final updated = (await repository.listProducts()).single;
    expect(updated.name, 'Widget Plus');
    expect(updated.sku, 'W-2');
    expect(updated.unit, 'box');
    expect(updated.defaultPrice, 20);
    expect(updated.stockQuantity, 12);
    expect(updated.isLowStock, isFalse);

    final firstPriceId = await repository.setCustomerPrice(
      partyId: customerId,
      productId: productId,
      customPrice: 18,
    );
    expect(
      await repository.productPriceForParty(
        partyId: customerId,
        productId: productId,
      ),
      18,
    );
    expect(
      await repository.productPriceForParty(
        partyId: supplierId,
        productId: productId,
      ),
      20,
    );

    final updatedPriceId = await repository.setCustomerPrice(
      partyId: customerId,
      productId: productId,
      customPrice: 17,
    );
    expect(updatedPriceId, firstPriceId);
    final customPrices = await repository.listCustomerPrices(productId);
    expect(customPrices, hasLength(1));
    expect(customPrices.single.partyName, 'Customer');
    expect(customPrices.single.customPrice, 17);
  });

  test(
    'purchase and order bills update stock, payments, and balances',
    () async {
      final supplierId = await repository.createParty(
        name: 'Supplier',
        type: PartyType.supplier,
        openingBalance: -10,
      );
      final customerId = await repository.createParty(
        name: 'Customer',
        type: PartyType.customer,
        openingBalance: 5,
      );
      final productId = await repository.createProduct(
        name: 'Widget',
        unit: 'each',
        defaultPrice: 15,
        stockQuantity: 1,
      );
      await repository.setCustomerPrice(
        partyId: customerId,
        productId: productId,
        customPrice: 12,
      );
      await database.update(
        'products',
        {'sync_status': 'synced'},
        where: 'id = ?',
        whereArgs: [productId],
      );

      expect(
        await repository.productPriceForParty(
          partyId: customerId,
          productId: productId,
        ),
        12,
      );
      expect(
        await repository.productPriceForParty(
          partyId: supplierId,
          productId: productId,
        ),
        15,
      );

      final purchase = await repository.saveBill(
        BillDraft(
          billNumber: 'P-001',
          type: BillType.purchase,
          partyId: supplierId,
          billDate: DateTime.utc(2026, 1, 1),
          paidAmount: 5,
          lines: [BillLine(productId: productId, quantity: 3, unitPrice: 10)],
        ),
      );
      expect(purchase.totalAmount, 30);
      expect(purchase.status, 'partially_paid');
      expect(purchase.hasNegativeStock, isFalse);
      final productSyncStatus = await database.query(
        'products',
        columns: ['sync_status'],
        where: 'id = ?',
        whereArgs: [productId],
      );
      expect(productSyncStatus.single['sync_status'], 'pending');

      final order = await repository.saveBill(
        BillDraft(
          billNumber: 'O-001',
          type: BillType.order,
          partyId: customerId,
          billDate: DateTime.utc(2026, 1, 2),
          paidAmount: 4,
          lines: [BillLine(productId: productId, quantity: 2, unitPrice: 12)],
        ),
      );
      expect(order.totalAmount, 24);
      expect(order.hasNegativeStock, isFalse);

      final negativeStockOrder = await repository.saveBill(
        BillDraft(
          billNumber: 'O-002',
          type: BillType.order,
          partyId: customerId,
          billDate: DateTime.utc(2026, 1, 3),
          lines: [BillLine(productId: productId, quantity: 5, unitPrice: 12)],
        ),
      );
      expect(negativeStockOrder.hasNegativeStock, isTrue);

      final stock = await database.query(
        'products',
        columns: ['stock_qty'],
        where: 'id = ?',
        whereArgs: [productId],
      );
      expect((stock.single['stock_qty'] as num).toDouble(), -3);

      final supplierBalance = await repository.partyBalance(supplierId);
      expect(supplierBalance.theyOweUs, 0);
      expect(supplierBalance.weOweThem, 35);

      final customerBalance = await repository.partyBalance(customerId);
      expect(customerBalance.theyOweUs, 85);
      expect(customerBalance.weOweThem, 0);

      await repository.recordPaymentIn(partyId: customerId, amount: 10);
      await repository.recordPaymentOut(partyId: supplierId, amount: 2);
      expect((await repository.partyBalance(customerId)).theyOweUs, 75);
      expect((await repository.partyBalance(supplierId)).weOweThem, 33);

      final billCount = Sqflite.firstIntValue(
        await database.rawQuery('SELECT COUNT(*) FROM bills'),
      );
      final ledgerCount = Sqflite.firstIntValue(
        await database.rawQuery('SELECT COUNT(*) FROM ledger_entries'),
      );
      expect(billCount, 3);
      expect(ledgerCount, 7);
    },
  );

  test(
    'failed bill transaction leaves no bill, ledger, or stock changes',
    () async {
      final customerId = await repository.createParty(
        name: 'Customer',
        type: PartyType.customer,
      );
      final productId = await repository.createProduct(
        name: 'Widget',
        unit: 'each',
        defaultPrice: 10,
        stockQuantity: 4,
      );

      await expectLater(
        repository.saveBill(
          BillDraft(
            billNumber: 'O-FAIL',
            type: BillType.order,
            partyId: customerId,
            billDate: DateTime.utc(2026, 1, 1),
            lines: [
              BillLine(productId: productId, quantity: 1, unitPrice: 10),
              const BillLine(productId: 999, quantity: 1, unitPrice: 10),
            ],
          ),
        ),
        throwsA(isA<StateError>()),
      );

      final stock = await database.query(
        'products',
        columns: ['stock_qty'],
        where: 'id = ?',
        whereArgs: [productId],
      );
      expect((stock.single['stock_qty'] as num).toDouble(), 4);
      expect(
        Sqflite.firstIntValue(
          await database.rawQuery('SELECT COUNT(*) FROM bills'),
        ),
        0,
      );
      expect(
        Sqflite.firstIntValue(
          await database.rawQuery('SELECT COUNT(*) FROM ledger_entries'),
        ),
        0,
      );
    },
  );

  test('records and lists general expenses newest first', () async {
    await repository.recordExpense(amount: 50, notes: 'Rent');
    await repository.recordExpense(amount: 12.5, notes: 'Transport');

    final expenses = await repository.listExpenses();

    expect(expenses, hasLength(2));
    expect(expenses.first.notes, 'Transport');
    expect(expenses.first.amount, 12.5);
    expect(expenses.last.notes, 'Rent');
    expect(expenses.last.amount, 50);
  });
}
