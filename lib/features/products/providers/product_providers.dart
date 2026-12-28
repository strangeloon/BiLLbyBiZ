import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final productsProvider = FutureProvider<List<ProductRecord>>((ref) async {
  final repository = await ref.watch(ledgerRepositoryProvider.future);
  return repository.listProducts();
});

final productCustomersProvider = FutureProvider<List<CustomerOption>>((
  ref,
) async {
  ref.watch(partiesProvider);
  final repository = await ref.watch(ledgerRepositoryProvider.future);
  return repository.listCustomers();
});

final productCustomerPricesProvider =
    FutureProvider.family<List<CustomerPriceRecord>, int>((
      ref,
      productId,
    ) async {
      ref.watch(partiesProvider);
      final repository = await ref.watch(ledgerRepositoryProvider.future);
      return repository.listCustomerPrices(productId);
    });
