import 'package:credit_ledger_app/core/app.dart';
import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/features/ledger/providers/expense_providers.dart';
import 'package:credit_ledger_app/features/bills/providers/bill_providers.dart';
import 'package:credit_ledger_app/features/bills/data/invoice_numbering.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:credit_ledger_app/features/products/providers/product_providers.dart';
import 'package:credit_ledger_app/features/settings/providers/business_settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  Future<void> pumpFrames(WidgetTester tester, {int count = 6}) async {
    for (var frame = 0; frame < count; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('shows the khata dashboard and party filters', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          partiesProvider.overrideWithValue(
            const AsyncData<List<PartySummary>>([
              PartySummary(
                id: 1,
                name: 'Asha Customer',
                phone: '9876543210',
                type: PartyType.customer,
                balance: 1200,
              ),
              PartySummary(
                id: 2,
                name: 'Bright Supplier',
                phone: null,
                type: PartyType.supplier,
                balance: -450,
              ),
            ]),
          ),
        ],
        child: const CreditLedgerApp(),
      ),
    );

    expect(find.text('Khata'), findsNWidgets(2));
    expect(find.text('You Will Get'), findsOneWidget);
    expect(find.text('You Will Give'), findsOneWidget);
    expect(find.text('Asha Customer'), findsOneWidget);
    expect(find.text('9876543210'), findsOneWidget);
    expect(find.text('Bright Supplier'), findsOneWidget);
    expect(find.byTooltip('Edit Asha Customer'), findsOneWidget);
    expect(find.byTooltip('Delete Asha Customer'), findsOneWidget);

    await tester.tap(find.text('Owes Me'));
    await tester.pump();
    expect(find.text('Asha Customer'), findsOneWidget);
    expect(find.text('Bright Supplier'), findsNothing);
    await tester.tap(find.byTooltip('Delete Asha Customer'));
    await tester.pump();
    expect(
      find.textContaining(
        'Related bills will move to Archived, custom rates will be removed',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pump();
  });

  testWidgets('party detail shows chronological payments and running balance', (
    tester,
  ) async {
    final party = const PartySummary(
      id: 1,
      name: 'Asha Customer',
      phone: '9876543210',
      type: PartyType.customer,
      balance: 1350,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          partiesProvider.overrideWithValue(AsyncData([party])),
          partyLedgerProvider(1).overrideWith(
            (ref) async => [
              LedgerActivity(
                entryType: 'receivable_sale',
                amount: 250,
                createdAt: DateTime.utc(2026, 1, 1),
                runningBalance: 1450,
                id: 1,
                referenceBillId: 99,
                billNumber: 'O-001',
                billType: 'order',
              ),
              LedgerActivity(
                entryType: 'payment_in',
                amount: 100,
                createdAt: DateTime.utc(2026, 1, 2),
                runningBalance: 1350,
                id: 2,
                notes: 'Part payment',
              ),
            ],
          ),
        ],
        child: const CreditLedgerApp(),
      ),
    );
    await pumpFrames(tester);
    await tester.tap(find.text('Asha Customer'));
    await pumpFrames(tester);

    expect(find.text('CURRENT BALANCE'), findsOneWidget);
    expect(find.text('Order bill'), findsOneWidget);
    expect(find.text('Payment received'), findsOneWidget);
    expect(find.text('Part payment'), findsOneWidget);
    expect(find.text('Running balance'), findsNWidgets(2));
    expect(find.text('Payment In'), findsOneWidget);
    expect(find.text('Payment Out'), findsOneWidget);
    expect(find.byTooltip('Edit party'), findsOneWidget);
    expect(find.byTooltip('Delete Asha Customer'), findsOneWidget);
    expect(find.byTooltip('Ledger entry actions'), findsOneWidget);
    await tester.tap(find.byTooltip('Ledger entry actions'));
    await tester.pump();
    expect(find.text('Edit entry'), findsOneWidget);
    expect(find.text('Delete entry'), findsOneWidget);
  });

  testWidgets('add party form exposes name, phone, type, and opening balance', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          partiesProvider.overrideWithValue(
            const AsyncData<List<PartySummary>>([]),
          ),
        ],
        child: const CreditLedgerApp(),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Add Customer / Supplier'));
    await pumpFrames(tester);

    expect(find.text('Add Customer / Supplier'), findsNWidgets(2));
    expect(find.text('Name'), findsOneWidget);
    expect(find.text('Phone (optional)'), findsOneWidget);
    expect(find.text('Party type'), findsOneWidget);
    expect(find.text('Opening balance'), findsOneWidget);
  });

  testWidgets('inventory highlights low stock and shows customer prices', (
    tester,
  ) async {
    const product = ProductRecord(
      id: 1,
      name: 'Widget',
      sku: 'W-1',
      unit: 'each',
      stockQuantity: 2,
      reorderLevel: 3,
      defaultPrice: 20,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          partiesProvider.overrideWithValue(
            const AsyncData<List<PartySummary>>([]),
          ),
          productsProvider.overrideWithValue(
            const AsyncData<List<ProductRecord>>([product]),
          ),
          productCustomersProvider.overrideWithValue(
            const AsyncData<List<CustomerOption>>([
              CustomerOption(id: 7, name: 'Asha Customer'),
            ]),
          ),
          productCustomerPricesProvider(1).overrideWithValue(
            AsyncData([
              CustomerPriceRecord(
                id: 1,
                partyId: 7,
                partyName: 'Asha Customer',
                customPrice: 18,
                updatedAt: DateTime.utc(2026, 1, 1),
              ),
            ]),
          ),
        ],
        child: const CreditLedgerApp(),
      ),
    );
    await tester.tap(find.text('Products').first);
    await pumpFrames(tester);

    expect(find.text('Products & Inventory'), findsOneWidget);
    expect(find.text('LOW STOCK'), findsOneWidget);
    expect(find.text('SKU: W-1'), findsOneWidget);
    expect(find.text('each'), findsOneWidget);
    expect(find.text('Default Price'), findsOneWidget);
    expect(find.byTooltip('Delete Widget'), findsOneWidget);

    await tester.tap(find.text('Widget'));
    await pumpFrames(tester);
    expect(find.text('Customer-Specific Prices'), findsOneWidget);
    expect(find.text('Asha Customer'), findsWidgets);
    expect(find.text('Custom price'), findsNWidgets(2));
    expect(find.byTooltip('Delete Widget'), findsNWidgets(2));
  });

  testWidgets('add product form contains inventory fields', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          partiesProvider.overrideWithValue(
            const AsyncData<List<PartySummary>>([]),
          ),
          productsProvider.overrideWithValue(
            const AsyncData<List<ProductRecord>>([]),
          ),
        ],
        child: const CreditLedgerApp(),
      ),
    );
    await tester.tap(find.text('Products').first);
    await tester.pump();
    await tester.tap(find.text('Add Product'));
    await pumpFrames(tester);

    expect(find.text('Product name'), findsOneWidget);
    expect(find.text('SKU (optional)'), findsOneWidget);
    expect(find.text('Unit (e.g. pcs, kg, box)'), findsOneWidget);
    expect(find.text('Current stock'), findsOneWidget);
    expect(find.text('Reorder level'), findsOneWidget);
    expect(find.text('Default price'), findsOneWidget);
    expect(find.text('HSN/SAC code'), findsOneWidget);
    expect(find.text('GST rate (%)'), findsOneWidget);
  });

  testWidgets('Bills tab exposes order and purchase bill creation', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billsProvider.overrideWithValue(
            const AsyncData<List<BillRecord>>([]),
          ),
          partiesProvider.overrideWithValue(
            const AsyncData<List<PartySummary>>([
              PartySummary(
                id: 1,
                name: 'Asha Customer',
                phone: null,
                type: PartyType.customer,
                balance: 0,
              ),
            ]),
          ),
          productsProvider.overrideWithValue(
            const AsyncData<List<ProductRecord>>([
              ProductRecord(
                id: 1,
                name: 'Widget',
                sku: 'W-1',
                unit: 'each',
                stockQuantity: 5,
                reorderLevel: 1,
                defaultPrice: 15,
              ),
            ]),
          ),
        ],
        child: const CreditLedgerApp(),
      ),
    );

    await tester.tap(find.text('Bills').last);
    await pumpFrames(tester);

    expect(find.text('Create Bill'), findsOneWidget);
    expect(find.text('Order Bill'), findsOneWidget);
    expect(find.text('Purchase Bill'), findsOneWidget);
    expect(find.text('Invoice No.'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
    final customerFormField = find.ancestor(
      of: find.text('Customer'),
      matching: find.byType(DropdownButtonFormField<int>),
    );
    final customerDropdown = tester.widget<DropdownButton<int>>(
      find.descendant(
        of: customerFormField,
        matching: find.byType(DropdownButton<int>),
      ),
    );
    expect(customerDropdown.isExpanded, isTrue);
    expect(
      (customerDropdown.items!.single.child as Text).overflow,
      TextOverflow.ellipsis,
    );
    expect(find.text('HSN/SAC'), findsOneWidget);
    expect(find.text('GST %'), findsOneWidget);
    expect(find.text('Disc %'), findsOneWidget);
    final invoiceFormField = find.ancestor(
      of: find.text('Invoice No.'),
      matching: find.byType(TextFormField),
    );
    final invoiceNumberField = tester.widget<TextField>(
      find.descendant(of: invoiceFormField, matching: find.byType(TextField)),
    );
    expect(
      invoiceNumberField.controller?.text,
      generateNextInvoiceNumber(DateTime.now(), const []),
    );
    expect(invoiceNumberField.readOnly, isFalse);
    expect(
      find.text(
        'The invoice number, date, and tax details are saved with the bill.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'Bills history shows searchable bill totals and detail controls',
    (tester) async {
      final bill = BillRecord(
        id: 8,
        billNumber: 'ORD-TEST-008',
        type: BillType.order,
        partyId: 1,
        partyName: 'Asha Customer',
        partyPhone: null,
        billDate: DateTime.utc(2026, 1, 2),
        totalAmount: 100,
        paidAmount: 30,
        status: 'partially_paid',
        pdfPath: null,
        lines: [
          BillItemRecord(
            productId: 4,
            productName: 'Widget',
            sku: 'W-1',
            unit: 'kg',
            quantity: 2,
            unitPrice: 50,
            lineTotal: 100,
            currentStock: 8,
          ),
        ],
      );
      final purchaseBill = BillRecord(
        id: 9,
        billNumber: 'PUR-TEST-009',
        type: BillType.purchase,
        partyId: 2,
        partyName: 'Bright Supplier',
        partyPhone: null,
        billDate: DateTime.utc(2026, 1, 3),
        totalAmount: 80,
        paidAmount: 80,
        status: 'paid',
        pdfPath: null,
        lines: bill.lines,
      );
      final archivedBill = BillRecord(
        id: 10,
        billNumber: 'ARCHIVE-TEST-010',
        type: BillType.order,
        partyId: 1,
        partyName: 'Asha Customer',
        partyPhone: null,
        billDate: DateTime.utc(2026, 1, 4),
        totalAmount: 100,
        paidAmount: 0,
        status: 'unpaid',
        pdfPath: null,
        lines: bill.lines,
        isActive: false,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            billsProvider.overrideWithValue(
              AsyncData([bill, purchaseBill, archivedBill]),
            ),
            partiesProvider.overrideWithValue(
              const AsyncData<List<PartySummary>>([]),
            ),
            productsProvider.overrideWithValue(
              const AsyncData<List<ProductRecord>>([
                ProductRecord(
                  id: 4,
                  name: 'Widget',
                  sku: 'W-1',
                  unit: 'kg',
                  stockQuantity: 8,
                  reorderLevel: 0,
                  defaultPrice: 50,
                ),
              ]),
            ),
          ],
          child: const CreditLedgerApp(),
        ),
      );
      await tester.tap(find.text('Bills').last);
      await pumpFrames(tester);
      await tester.tap(find.text('All Bills'));
      await pumpFrames(tester);

      expect(find.text('ORD-TEST-008'), findsOneWidget);
      expect(find.text('PUR-TEST-009'), findsOneWidget);
      expect(find.text('ARCHIVE-TEST-010'), findsNothing);
      await tester.enterText(
        find
            .byWidgetPredicate(
              (widget) => widget.runtimeType.toString() == 'TextField',
            )
            .first,
        'Asha Customer',
      );
      await tester.pump();
      expect(find.text('ORD-TEST-008'), findsOneWidget);
      expect(find.text('PUR-TEST-009'), findsNothing);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump();

      expect(find.text('Asha Customer'), findsOneWidget);
      expect(find.text('Partial'), findsNWidgets(2));
      expect(find.text('Total'), findsNWidgets(2));
      expect(find.text('Paid'), findsNWidgets(4));
      expect(find.text('Due'), findsNWidgets(2));

      await tester.tap(find.text('ORD-TEST-008'));
      await pumpFrames(tester);
      expect(find.text('View / Share PDF'), findsOneWidget);
      expect(find.text('Record Partial Payment'), findsOneWidget);
      expect(find.text('Edit Bill'), findsOneWidget);
      expect(find.text('Delete Bill'), findsOneWidget);

      await tester.tap(find.text('Edit Bill'));
      await pumpFrames(tester);
      expect(find.byTooltip('Close edit bill'), findsOneWidget);
      expect(find.text('Quantity'), findsOneWidget);
      expect(find.text('Unit price'), findsOneWidget);
      expect(find.text('HSN/SAC'), findsOneWidget);
      expect(find.text('GST %'), findsOneWidget);
      expect(find.text('Disc %'), findsOneWidget);
      expect(find.text('New total'), findsOneWidget);
      expect(find.text('Already paid'), findsOneWidget);

      await tester.tap(find.byTooltip('Close edit bill'));
      await pumpFrames(tester);
      await tester.ensureVisible(find.text('Archived'));
      await tester.pump();
      await tester.tap(find.text('Archived'));
      await pumpFrames(tester);
      expect(find.text('ARCHIVE-TEST-010'), findsOneWidget);
    },
  );

  testWidgets('Expenses tab offers categorized expense entry', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          partiesProvider.overrideWithValue(
            const AsyncData<List<PartySummary>>([]),
          ),
          expensesProvider.overrideWithValue(
            const AsyncData<List<ExpenseRecord>>([]),
          ),
        ],
        child: const CreditLedgerApp(),
      ),
    );

    await tester.tap(find.text('Expenses').last);
    await pumpFrames(tester);
    expect(find.text('Expense history'), findsOneWidget);

    await tester.tap(find.text('Add Expense'));
    await pumpFrames(tester);
    expect(find.text('Log an expense'), findsOneWidget);
    expect(find.text('Category'), findsOneWidget);
    expect(find.text('Amount'), findsOneWidget);
    expect(find.text('Save expense'), findsOneWidget);
  });

  testWidgets('Settings tab explains that cloud sync is optional', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          partiesProvider.overrideWithValue(
            const AsyncData<List<PartySummary>>([]),
          ),
          businessSettingsProvider.overrideWithValue(
            const AsyncData(BusinessSettings()),
          ),
          archiveRetentionSettingsProvider.overrideWithValue(
            const AsyncData(ArchiveRetentionSettings()),
          ),
        ],
        child: const CreditLedgerApp(),
      ),
    );

    await tester.tap(find.text('Settings').last);
    await pumpFrames(tester);

    expect(find.text('Archived Bills Retention'), findsOneWidget);
    expect(find.text('Delete archives now'), findsOneWidget);
    expect(find.text('Cloud Sync'), findsOneWidget);
    expect(
      find.textContaining('Cloud sync is not configured.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Local data remains available offline.'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Delete archives now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete archives now'));
    await pumpFrames(tester);
    expect(find.text('Retention cutoff'), findsOneWidget);
    expect(find.text('All archived'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await pumpFrames(tester);
  });
}
