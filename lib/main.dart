import 'dart:developer' as developer;

import 'package:credit_ledger_app/core/app.dart';
import 'package:credit_ledger_app/core/sync/supabase_config.dart';
import 'package:credit_ledger_app/core/sync/sync_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    sqflite.databaseFactory = databaseFactoryFfiWeb;
  }
  await initializeDateFormatting('en_IN');
  SupabaseClient? supabaseClient;
  String? supabaseInitializationError;
  if (SupabaseConfig.isConfigured) {
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url.trim(),
        publishableKey: SupabaseConfig.anonKey.trim(),
      );
      supabaseClient = Supabase.instance.client;
    } catch (error, stackTrace) {
      supabaseInitializationError = error.toString();
      developer.log(
        'Optional Supabase initialization failed.',
        name: 'credit_ledger_app.sync',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }
  runApp(
    ProviderScope(
      overrides: [
        supabaseClientProvider.overrideWithValue(supabaseClient),
        supabaseInitializationErrorProvider.overrideWithValue(
          supabaseInitializationError,
        ),
      ],
      child: const CreditLedgerApp(),
    ),
  );
}
