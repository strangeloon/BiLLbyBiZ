import 'dart:convert';

import 'package:credit_ledger_app/core/database/app_database.dart';
import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/features/bills/data/bill_invoice_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

  test('smoke workflow applies custom pricing, bill payments, stock, balances, and PDF', () async {
    final customerId = await repository.createParty(
      name: 'Asha Customer',
      type: PartyType.customer,
      openingBalance: 100,
    );
    final supplierId = await repository.createParty(
      name: 'Bright Supplier',
      type: PartyType.supplier,
      openingBalance: -40,
    );
    final orderProductId = await repository.createProduct(
      name: 'Widget Alpha',
      sku: 'A-1',
      unit: 'each',
      defaultPrice: 10,
      stockQuantity: 20,
    );
    final purchaseProductId = await repository.createProduct(
      name: 'Widget Beta',
      sku: 'B-1',
      unit: 'box',
      defaultPrice: 25,
      stockQuantity: 2,
    );
    await repository.setCustomerPrice(
      partyId: customerId,
      productId: orderProductId,
      customPrice: 8.5,
    );
    expect(
      await repository.productPriceForParty(
        partyId: customerId,
        productId: orderProductId,
      ),
      8.5,
    );
    expect(
      await repository.productPriceForParty(
        partyId: customerId,
        productId: purchaseProductId,
      ),
      25,
    );

    final orderDate = DateTime.utc(2026, 12, 27);
    final order = await repository.saveBill(
      BillDraft(
        billNumber: 'ORD-SMOKE-001',
        type: BillType.order,
        partyId: customerId,
        billDate: orderDate,
        paidAmount: 10,
        lines: [
          BillLine(productId: orderProductId, quantity: 3, unitPrice: 8.5),
        ],
      ),
    );
    expect(order.totalAmount, 25.5);
    expect(order.status, 'partially_paid');
    expect((await _stockFor(database, orderProductId)).toDouble(), 17);
    final customerBalance = await repository.partyBalance(customerId);
    expect(customerBalance.theyOweUs, 115.5);
    expect(customerBalance.weOweThem, 0);

    final orderPdf = await BillInvoiceService().buildPdf(
      BillInvoiceData(
        billNumber: 'ORD-SMOKE-001',
        billType: 'order',
        billDate: orderDate,
        partyName: 'Asha Customer',
        lines: const [
          BillInvoiceLine(
            name: 'Widget Alpha',
            sku: 'A-1',
            unit: 'each',
            quantity: 3,
            unitPrice: 8.5,
            lineTotal: 25.5,
          ),
        ],
        totalAmount: 25.5,
        paidAmount: 10,
      ),
    );
    expect(orderPdf.take(5), ascii.encode('%PDF-'));

    final purchase = await repository.saveBill(
      BillDraft(
        billNumber: 'PUR-SMOKE-001',
        type: BillType.purchase,
        partyId: supplierId,
        billDate: DateTime.utc(2026, 12, 28),
        paidAmount: 20,
        lines: [
          BillLine(productId: purchaseProductId, quantity: 5, unitPrice: 25),
        ],
      ),
    );
    expect(purchase.totalAmount, 125);
    expect(purchase.status, 'partially_paid');
    expect((await _stockFor(database, purchaseProductId)).toDouble(), 7);
    final supplierBalance = await repository.partyBalance(supplierId);
    expect(supplierBalance.theyOweUs, 0);
    expect(supplierBalance.weOweThem, 145);
  });
}

Future<num> _stockFor(Database database, int productId) async {
  final rows = await database.query(
    'products',
    columns: ['stock_qty'],
    where: 'id = ?',
    whereArgs: [productId],
  );
  return rows.single['stock_qty']! as num;
}
