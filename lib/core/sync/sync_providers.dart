import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/core/sync/sync_service.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final supabaseClientProvider = Provider<SupabaseClient?>((ref) => null);

final supabaseInitializationErrorProvider = Provider<String?>((ref) => null);

final syncServiceProvider = FutureProvider<SyncService?>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return null;
  }
  final LedgerRepository repository = await ref.watch(
    ledgerRepositoryProvider.future,
  );
  return SyncService(client: client, database: repository.database);
});
