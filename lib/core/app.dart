import 'dart:async';
import 'dart:developer' as developer;

import 'package:credit_ledger_app/core/constants/app_constants.dart';
import 'package:credit_ledger_app/features/bills/providers/bill_providers.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:credit_ledger_app/core/sync/sync_settings_screen.dart';
import 'package:credit_ledger_app/core/theme/app_theme.dart';
import 'package:credit_ledger_app/features/bills/presentation/bills_screen.dart';
import 'package:credit_ledger_app/features/ledger/presentation/expenses_screen.dart';
import 'package:credit_ledger_app/features/parties/presentation/parties_dashboard_screen.dart';
import 'package:credit_ledger_app/features/products/presentation/products_inventory_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class CreditLedgerApp extends ConsumerStatefulWidget {
  const CreditLedgerApp({super.key});

  @override
  ConsumerState<CreditLedgerApp> createState() => _CreditLedgerAppState();
}

class _CreditLedgerAppState extends ConsumerState<CreditLedgerApp>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  bool _autoPurgeRunning = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_purgeArchivesAutomatically());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_purgeArchivesAutomatically());
    }
  }

  Future<void> _purgeArchivesAutomatically() async {
    if (_autoPurgeRunning) return;
    _autoPurgeRunning = true;
    try {
      final repository = await ref.read(ledgerRepositoryProvider.future);
      final purgedCount = await repository.purgeArchivedBills();
      if (mounted && purgedCount > 0) {
        ref.invalidate(billsProvider);
      }
    } catch (error, stackTrace) {
      developer.log(
        'Automatic archived-bill purge failed.',
        name: 'credit_ledger_app.archive_retention',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      _autoPurgeRunning = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      theme: AppTheme.light,
      home: Scaffold(
        body: switch (_selectedIndex) {
          0 => const PartiesDashboardScreen(),
          1 => const ProductsInventoryScreen(),
          2 => const BillsScreen(),
          3 => const ExpensesScreen(),
          _ => const SyncSettingsScreen(),
        },
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (index) {
            setState(() => _selectedIndex = index);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet),
              label: 'Khata',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2),
              label: 'Products',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Bills',
            ),
            NavigationDestination(
              icon: Icon(Icons.payments_outlined),
              selectedIcon: Icon(Icons.payments),
              label: 'Expenses',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
