import 'dart:async';

import 'package:credit_ledger_app/core/database/app_database.dart';
import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

final ledgerRepositoryProvider = FutureProvider<LedgerRepository>((ref) async {
  final Database database = await AppDatabase.open();
  ref.onDispose(() {
    unawaited(database.close());
  });
  return LedgerRepository(database);
});

final partiesProvider = FutureProvider<List<PartySummary>>((ref) async {
  final repository = await ref.watch(ledgerRepositoryProvider.future);
  return repository.listParties();
});

final partyLedgerProvider = FutureProvider.family<List<LedgerActivity>, int>((
  ref,
  partyId,
) async {
  final repository = await ref.watch(ledgerRepositoryProvider.future);
  return repository.partyLedger(partyId);
});
