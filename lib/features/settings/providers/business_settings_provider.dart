import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final businessSettingsProvider = FutureProvider<BusinessSettings>((ref) async {
  final repository = await ref.watch(ledgerRepositoryProvider.future);
  return repository.businessSettings();
});

final archiveRetentionSettingsProvider =
    FutureProvider<ArchiveRetentionSettings>((ref) async {
      final repository = await ref.watch(ledgerRepositoryProvider.future);
      return repository.archiveRetentionSettings();
    });
