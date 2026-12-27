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
        'address_line1',
        'address_line2',
        'state_name',
        'state_code',
        'gstin',
        'udyam_no',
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
        'hsn_code',
        'gst_rate',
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
        'delivery_note',
        'payment_terms',
        'supplier_ref',
        'other_ref',
        'buyer_order_no',
        'buyer_order_date',
        'despatch_doc_no',
        'delivery_note_date',
        'despatched_through',
        'destination',
        'terms_of_delivery',
        'subtotal',
        'cgst_amount',
        'sgst_amount',
        'round_off',
        'total_qty',
        'updated_at',
        'sync_status',
        'is_deleted',
      ],
      'bill_items': [
        'id',
        'bill_id',
        'product_id',
        'qty',
        'unit_price',
        'line_total',
        'hsn_code',
        'gst_rate',
        'disc_pct',
        'is_deleted',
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
        'is_deleted',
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
    'customer price options include normalized customer types and both parties',
    () async {
      await database.execute('PRAGMA ignore_check_constraints = ON');
      final customerId = await database.insert('parties', {
        'name': 'Customer One',
        'type': ' Customer ',
        'opening_balance': 0,
        'updated_at': DateTime.utc(2026).toIso8601String(),
      });
      final bothId = await database.insert('parties', {
        'name': 'Customer and Supplier',
        'type': 'BoTh',
        'opening_balance': 0,
        'updated_at': DateTime.utc(2026).toIso8601String(),
      });
      await database.insert('parties', {
        'name': 'Supplier Only',
        'type': ' SuPpLiEr ',
        'opening_balance': 0,
        'updated_at': DateTime.utc(2026).toIso8601String(),
      });
      final productId = await repository.createProduct(
        name: 'Widget',
        unit: 'each',
        stockQuantity: 1,
        reorderLevel: 0,
        defaultPrice: 10,
      );
      await repository.setCustomerPrice(
        partyId: customerId,
        productId: productId,
        customPrice: 8,
      );

      final customers = await repository.listCustomers();

      expect(
        customers.map((customer) => customer.id),
        unorderedEquals([customerId, bothId]),
      );
    },
  );

  test('bill records preserve party tax details and line HSN', () async {
    final partyId = await repository.createParty(
      name: 'WARSHI ENTERPRISE',
      type: PartyType.customer,
      addressLine1: '4A GJ KHAN ROAD',
      addressLine2: 'kolkata: 700039',
      stateName: 'west bengal, india',
      stateCode: '19',
      gstin: 'GSTIN-REFERENCE',
      udyamNo: 'UDYAM-REFERENCE',
    );
    final productId = await repository.createProduct(
      name: 'Dermacron Brown GG',
      unit: 'kg',
      defaultPrice: 765,
      hsnCode: '32041217',
      gstRate: 18,
    );
    await repository.saveBill(
      BillDraft(
        billNumber: '040/26-27',
        type: BillType.order,
        partyId: partyId,
        billDate: DateTime(2026, 9, 4),
        lines: [
          BillLine(
            productId: productId,
            quantity: 22.5,
            unitPrice: 765,
            hsnCode: '32041217',
            gstRate: 18,
          ),
        ],
      ),
    );

    final bill = (await repository.listBills()).single;
    expect(bill.partyAddressLine1, '4A GJ KHAN ROAD');
    expect(bill.partyAddressLine2, 'kolkata: 700039');
    expect(bill.partyStateName, 'west bengal, india');
    expect(bill.partyStateCode, '19');
    expect(bill.partyGstin, 'GSTIN-REFERENCE');
    expect(bill.partyUdyamNo, 'UDYAM-REFERENCE');
    expect(bill.lines.single.hsnCode, '32041217');
    expect(bill.lines.single.gstRate, 18);
  });

  test('duplicate active bill numbers do not change stock or khata', () async {
    final partyId = await repository.createParty(
      name: 'Customer',
      type: PartyType.customer,
    );
    final productId = await repository.createProduct(
      name: 'Widget',
      unit: 'each',
      defaultPrice: 10,
      stockQuantity: 5,
    );
    final draft = BillDraft(
      billNumber: '001/26-27',
      type: BillType.order,
      partyId: partyId,
      billDate: DateTime.utc(2026, 9, 4),
      lines: [
        BillLine(productId: productId, quantity: 2, unitPrice: 10, gstRate: 0),
      ],
    );

    await repository.saveBill(draft);
    await expectLater(
      repository.saveBill(draft),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('already in use'),
        ),
      ),
    );

    expect((await repository.listProducts()).single.stockQuantity, 3);
    expect((await repository.partyBalance(partyId)).theyOweUs, 20);
    expect(await repository.listBills(), hasLength(1));
  });

  test(
    'party edits update details, opening balance, and sync status',
    () async {
      final partyId = await repository.createParty(
        name: 'Old name',
        type: PartyType.customer,
        openingBalance: 100,
      );
      await repository.recordPaymentIn(partyId: partyId, amount: 20);

      await repository.updateParty(
        id: partyId,
        name: 'New name',
        type: PartyType.both,
        phone: '1234567890',
        addressLine1: 'Address 1',
        addressLine2: 'Address 2',
        stateName: 'West Bengal',
        stateCode: '19',
        gstin: 'GSTIN-1',
        udyamNo: 'UDYAM-1',
        openingBalance: 150,
      );

      final party = (await repository.listParties()).single;
      expect(party.name, 'New name');
      expect(party.type, PartyType.both);
      expect(party.phone, '1234567890');
      expect(party.addressLine1, 'Address 1');
      expect(party.addressLine2, 'Address 2');
      expect(party.stateName, 'West Bengal');
      expect(party.stateCode, '19');
      expect(party.gstin, 'GSTIN-1');
      expect(party.udyamNo, 'UDYAM-1');
      expect(party.openingBalance, 150);
      expect(party.balance, 130);
      expect((await repository.partyLedger(partyId)).last.runningBalance, 130);
      expect(
        (await database.query(
          'parties',
          columns: ['sync_status'],
          where: 'id = ?',
          whereArgs: [partyId],
        )).single['sync_status'],
        'pending',
      );
    },
  );

  test('manual ledger entries edit and delete transactionally', () async {
    final partyId = await repository.createParty(
      name: 'Customer',
      type: PartyType.customer,
      openingBalance: 200,
    );
    final paymentId = await repository.recordPaymentIn(
      partyId: partyId,
      amount: 40,
      notes: 'Original payment',
    );
    var activities = await repository.partyLedger(partyId);
    expect(activities.single.isManuallyEditable, isTrue);
    expect(activities.single.runningBalance, 160);

    await repository.updateManualLedgerEntry(
      entryId: paymentId,
      partyId: partyId,
      amount: 25,
      entryDate: DateTime.utc(2026, 9, 4),
      notes: 'Corrected payment',
    );
    activities = await repository.partyLedger(partyId);
    expect(activities.single.amount, 25);
    expect(activities.single.notes, 'Corrected payment');
    expect(activities.single.runningBalance, 175);

    await repository.deleteManualLedgerEntry(
      entryId: paymentId,
      partyId: partyId,
    );
    expect(await repository.partyLedger(partyId), isEmpty);
    expect((await repository.partyBalance(partyId)).theyOweUs, 200);
    expect(
      (await database.query(
        'ledger_entries',
        columns: ['is_deleted', 'sync_status'],
        where: 'id = ?',
        whereArgs: [paymentId],
      )).single,
      {'is_deleted': 1, 'sync_status': 'pending'},
    );
  });

  test(
    'bill-linked ledger entries cannot be edited or deleted as manual',
    () async {
      final partyId = await repository.createParty(
        name: 'Customer',
        type: PartyType.customer,
      );
      final productId = await repository.createProduct(
        name: 'Widget',
        unit: 'each',
        defaultPrice: 10,
      );
      await repository.saveBill(
        BillDraft(
          billNumber: 'O-MANUAL-GUARD',
          type: BillType.order,
          partyId: partyId,
          billDate: DateTime.utc(2026, 9, 4),
          lines: [BillLine(productId: productId, quantity: 1, unitPrice: 10)],
        ),
      );
      final billEntry = (await repository.partyLedger(partyId)).single;
      expect(billEntry.isManuallyEditable, isFalse);
      await expectLater(
        repository.updateManualLedgerEntry(
          entryId: billEntry.id!,
          partyId: partyId,
          amount: 1,
          entryDate: billEntry.createdAt,
        ),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        repository.deleteManualLedgerEntry(
          entryId: billEntry.id!,
          partyId: partyId,
        ),
        throwsA(isA<StateError>()),
      );
      expect((await repository.partyBalance(partyId)).theyOweUs, 10);
    },
  );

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

  test(
    'order payments can be marked paid and unpaid without double counting',
    () async {
      final customerId = await repository.createParty(
        name: 'Customer',
        type: PartyType.customer,
      );
      final productId = await repository.createProduct(
        name: 'Widget',
        unit: 'kg',
        defaultPrice: 10,
        stockQuantity: 20,
      );
      final bill = await repository.saveBill(
        BillDraft(
          billNumber: 'O-PAY-1',
          type: BillType.order,
          partyId: customerId,
          billDate: DateTime.utc(2026, 1, 1),
          paidAmount: 25,
          lines: [BillLine(productId: productId, quantity: 10, unitPrice: 10)],
        ),
      );

      expect((await repository.partyBalance(customerId)).theyOweUs, 75);
      await repository.markBillPaid(bill.id, DateTime.utc(2026, 1, 2), 'UPI');
      expect((await repository.partyBalance(customerId)).theyOweUs, 0);
      expect((await repository.billDetails(bill.id)).status, 'paid');
      final activePayments = await database.query(
        'ledger_entries',
        columns: ['amount'],
        where: 'reference_bill_id = ? AND entry_type = ? AND is_deleted = 0',
        whereArgs: [bill.id, 'payment_in'],
      );
      expect(
        activePayments.fold<double>(
          0,
          (sum, row) => sum + (row['amount'] as num).toDouble(),
        ),
        100,
      );

      await repository.markBillUnpaid(bill.id);
      expect((await repository.partyBalance(customerId)).theyOweUs, 100);
      expect((await repository.billDetails(bill.id)).status, 'unpaid');
      expect(
        Sqflite.firstIntValue(
          await database.rawQuery(
            "SELECT COUNT(*) FROM ledger_entries "
            "WHERE reference_bill_id = ? AND entry_type = 'payment_in' "
            "AND is_deleted = 0",
            [bill.id],
          ),
        ),
        0,
      );
    },
  );

  test(
    'partial bill payments increase khata payment total and status',
    () async {
      final supplierId = await repository.createParty(
        name: 'Supplier',
        type: PartyType.supplier,
      );
      final productId = await repository.createProduct(
        name: 'Widget',
        unit: 'each',
        defaultPrice: 50,
        stockQuantity: 0,
      );
      final bill = await repository.saveBill(
        BillDraft(
          billNumber: 'P-PART-1',
          type: BillType.purchase,
          partyId: supplierId,
          billDate: DateTime.utc(2026, 1, 1),
          lines: [BillLine(productId: productId, quantity: 2, unitPrice: 50)],
        ),
      );

      await repository.recordBillPayment(
        billId: bill.id,
        amount: 35,
        paymentDate: DateTime.utc(2026, 1, 2),
        mode: 'Cash',
      );

      expect((await repository.partyBalance(supplierId)).weOweThem, 65);
      expect((await repository.billDetails(bill.id)).status, 'partially_paid');
      expect((await repository.billDetails(bill.id)).paidAmount, 35);
    },
  );

  test('editing bill lines atomically updates stock and khata', () async {
    final customerId = await repository.createParty(
      name: 'Customer',
      type: PartyType.customer,
    );
    final firstProductId = await repository.createProduct(
      name: 'First',
      unit: 'each',
      defaultPrice: 10,
      stockQuantity: 10,
    );
    final secondProductId = await repository.createProduct(
      name: 'Second',
      unit: 'each',
      defaultPrice: 20,
      stockQuantity: 3,
    );
    final bill = await repository.saveBill(
      BillDraft(
        billNumber: 'O-EDIT-1',
        type: BillType.order,
        partyId: customerId,
        billDate: DateTime.utc(2026, 1, 1),
        paidAmount: 5,
        lines: [
          BillLine(productId: firstProductId, quantity: 3, unitPrice: 10),
        ],
      ),
    );

    await repository.updateBill(
      billId: bill.id,
      billNumber: 'O-EDIT-2',
      billDate: DateTime.utc(2026, 1, 2),
      partyId: customerId,
      lines: [BillLine(productId: secondProductId, quantity: 1, unitPrice: 20)],
    );

    final updatedBill = await repository.billDetails(bill.id);
    expect(updatedBill.billNumber, 'O-EDIT-2');
    expect(updatedBill.totalAmount, 20);
    expect(updatedBill.paidAmount, 5);
    expect(updatedBill.lines.single.productId, secondProductId);
    expect((await repository.partyBalance(customerId)).theyOweUs, 15);
    final stocks = await repository.listProducts();
    expect(
      stocks
          .firstWhere((product) => product.id == firstProductId)
          .stockQuantity,
      10,
    );
    expect(
      stocks
          .firstWhere((product) => product.id == secondProductId)
          .stockQuantity,
      2,
    );

    await expectLater(
      repository.updateBill(
        billId: bill.id,
        billNumber: 'O-EDIT-INVALID',
        billDate: DateTime.utc(2026, 1, 3),
        partyId: customerId,
        lines: [
          BillLine(productId: secondProductId, quantity: 1, unitPrice: 4),
        ],
      ),
      throwsA(isA<ArgumentError>()),
    );
    expect((await repository.billDetails(bill.id)).totalAmount, 20);
    expect((await repository.partyBalance(customerId)).theyOweUs, 15);
  });

  test('deleting a purchase restores stock and payable khata', () async {
    final supplierId = await repository.createParty(
      name: 'Supplier',
      type: PartyType.supplier,
    );
    final productId = await repository.createProduct(
      name: 'Widget',
      unit: 'kg',
      defaultPrice: 12,
      stockQuantity: 4,
    );
    final beforeBalance = await repository.partyBalance(supplierId);
    final purchase = await repository.saveBill(
      BillDraft(
        billNumber: 'P-DELETE-1',
        type: BillType.purchase,
        partyId: supplierId,
        billDate: DateTime.utc(2026, 1, 1),
        lines: [BillLine(productId: productId, quantity: 3, unitPrice: 12)],
      ),
    );
    expect((await repository.listProducts()).single.stockQuantity, 7);
    expect((await repository.partyBalance(supplierId)).weOweThem, 36);

    final result = await repository.deleteBillAndReverse(purchase.id);

    expect(result.hadNegativeStock, isFalse);
    expect(result.balanceReversed, 36);
    expect((await repository.listProducts()).single.stockQuantity, 4);
    expect(
      (await repository.partyBalance(supplierId)).weOweThem,
      beforeBalance.weOweThem,
    );
    expect(await repository.listBills(), isEmpty);
    final billRow = (await database.query(
      'bills',
      columns: ['is_deleted'],
      where: 'id = ?',
      whereArgs: [purchase.id],
    )).single;
    expect(billRow['is_deleted'], 1);
  });

  test('deleting an order restores stock and receivable khata', () async {
    final customerId = await repository.createParty(
      name: 'Customer',
      type: PartyType.customer,
    );
    final productId = await repository.createProduct(
      name: 'Widget',
      unit: 'each',
      defaultPrice: 20,
      stockQuantity: 9,
    );
    final order = await repository.saveBill(
      BillDraft(
        billNumber: 'O-DELETE-1',
        type: BillType.order,
        partyId: customerId,
        billDate: DateTime.utc(2026, 1, 1),
        paidAmount: 10,
        lines: [BillLine(productId: productId, quantity: 4, unitPrice: 20)],
      ),
    );
    expect((await repository.listProducts()).single.stockQuantity, 5);
    expect((await repository.partyBalance(customerId)).theyOweUs, 70);

    final result = await repository.deleteBillAndReverse(order.id);

    expect(result.hadNegativeStock, isFalse);
    expect(result.balanceReversed, 70);
    expect((await repository.listProducts()).single.stockQuantity, 9);
    expect((await repository.partyBalance(customerId)).theyOweUs, 0);
    expect(await repository.listBills(), isEmpty);
    expect(
      Sqflite.firstIntValue(
        await database.rawQuery(
          'SELECT COUNT(*) FROM bill_items WHERE bill_id = ? AND is_deleted = 0',
          [order.id],
        ),
      ),
      0,
    );
  });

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
