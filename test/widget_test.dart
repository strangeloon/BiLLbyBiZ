import 'package:credit_ledger_app/core/app.dart';
import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/features/ledger/providers/expense_providers.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:credit_ledger_app/features/products/providers/product_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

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

    await tester.tap(find.text('Owes Me'));
    await tester.pump();
    expect(find.text('Asha Customer'), findsOneWidget);
    expect(find.text('Bright Supplier'), findsNothing);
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
                billNumber: 'O-001',
                billType: 'order',
              ),
              LedgerActivity(
                entryType: 'payment_in',
                amount: 100,
                createdAt: DateTime.utc(2026, 1, 2),
                runningBalance: 1350,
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

    await tester.tap(find.text('Widget'));
    await pumpFrames(tester);
    expect(find.text('Customer-Specific Prices'), findsOneWidget);
    expect(find.text('Asha Customer'), findsWidgets);
    expect(find.text('Custom price'), findsNWidgets(2));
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
  });

  testWidgets('Bills tab exposes order and purchase bill creation', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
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
    expect(
      find.text(
        'A unique bill number and A4 PDF will be created when you save.',
      ),
      findsOneWidget,
    );
  });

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

  testWidgets('Sync tab explains that cloud sync is optional', (tester) async {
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

    await tester.tap(find.text('Sync').last);
    await pumpFrames(tester);

    expect(find.text('Cloud Sync'), findsOneWidget);
    expect(
      find.textContaining('Cloud sync is not configured.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Local data remains available offline.'),
      findsOneWidget,
    );
  });
}
