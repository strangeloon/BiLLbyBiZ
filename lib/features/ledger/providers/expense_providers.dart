import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final expensesProvider = FutureProvider<List<ExpenseRecord>>((ref) async {
  final repository = await ref.watch(ledgerRepositoryProvider.future);
  return repository.listExpenses();
});
