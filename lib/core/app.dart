import 'package:credit_ledger_app/core/constants/app_constants.dart';
import 'package:credit_ledger_app/core/sync/sync_settings_screen.dart';
import 'package:credit_ledger_app/core/theme/app_theme.dart';
import 'package:credit_ledger_app/features/bills/presentation/bill_creation_screen.dart';
import 'package:credit_ledger_app/features/ledger/presentation/expenses_screen.dart';
import 'package:credit_ledger_app/features/parties/presentation/parties_dashboard_screen.dart';
import 'package:credit_ledger_app/features/products/presentation/products_inventory_screen.dart';
import 'package:material_ui/material_ui.dart';

class CreditLedgerApp extends StatefulWidget {
  const CreditLedgerApp({super.key});

  @override
  State<CreditLedgerApp> createState() => _CreditLedgerAppState();
}

class _CreditLedgerAppState extends State<CreditLedgerApp> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      theme: AppTheme.light,
      home: Scaffold(
        body: switch (_selectedIndex) {
          0 => const PartiesDashboardScreen(),
          1 => const ProductsInventoryScreen(),
          2 => const BillCreationScreen(),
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
              icon: Icon(Icons.cloud_sync_outlined),
              selectedIcon: Icon(Icons.cloud_sync),
              label: 'Sync',
            ),
          ],
        ),
      ),
    );
  }
}
