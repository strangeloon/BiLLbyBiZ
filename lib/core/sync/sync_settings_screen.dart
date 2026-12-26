import 'dart:async';

import 'package:credit_ledger_app/core/sync/supabase_config.dart';
import 'package:credit_ledger_app/core/sync/sync_providers.dart';
import 'package:credit_ledger_app/features/ledger/providers/expense_providers.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:credit_ledger_app/features/products/providers/product_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SyncSettingsScreen extends ConsumerStatefulWidget {
  const SyncSettingsScreen({super.key});

  @override
  ConsumerState<SyncSettingsScreen> createState() => _SyncSettingsScreenState();
}

class _SyncSettingsScreenState extends ConsumerState<SyncSettingsScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  StreamSubscription<AuthState>? _authSubscription;
  bool _authBusy = false;
  bool _syncBusy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _authSubscription = ref
        .read(supabaseClientProvider)
        ?.auth
        .onAuthStateChange
        .listen((_) {
          if (mounted) {
            setState(() {
              _message = null;
            });
          }
        });
  }

  @override
  void dispose() {
    unawaited(_authSubscription?.cancel());
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = ref.watch(supabaseClientProvider);
    final initializationError = ref.watch(supabaseInitializationErrorProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.cloud_sync_outlined),
            SizedBox(width: 10),
            Text('Cloud Sync'),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SyncInfoCard(),
                  const SizedBox(height: 16),
                  if (!SupabaseConfig.isConfigured)
                    _SyncMessageCard(
                      icon: Icons.cloud_off_outlined,
                      message:
                          'Cloud sync is not configured. The app continues to '
                          'work locally. Build with SUPABASE_URL and '
                          'SUPABASE_ANON_KEY to enable it.',
                    )
                  else if (client == null)
                    _SyncMessageCard(
                      icon: Icons.error_outline,
                      message:
                          initializationError ??
                          'Supabase could not be initialized. Check the '
                              'configuration and restart the app.',
                    )
                  else if (client.auth.currentUser == null)
                    _buildSignInForm(client)
                  else
                    _buildSignedIn(client),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignInForm(SupabaseClient client) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sign in as the ledger owner',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Create the owner account in Supabase Authentication first. '
              'This screen does not allow public account registration.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.username],
              decoration: const InputDecoration(
                labelText: 'Owner email',
                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              decoration: const InputDecoration(
                labelText: 'Password',
                prefixIcon: Icon(Icons.lock_outline),
              ),
              onSubmitted: (_) => _signIn(client),
            ),
            if (_message != null) ...[
              const SizedBox(height: 10),
              Text(
                _message!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _authBusy ? null : () => _signIn(client),
                child: _authBusy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Sign in'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSignedIn(SupabaseClient client) {
    final user = client.auth.currentUser!;
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(child: Icon(Icons.verified_user_outlined)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Signed in as owner',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        user.email ?? 'Authenticated Supabase user',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_message != null) ...[
              Text(_message!),
              const SizedBox(height: 12),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _syncBusy ? null : _syncNow,
                icon: _syncBusy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync),
                label: Text(_syncBusy ? 'Syncing...' : 'Sync now'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _authBusy || _syncBusy ? null : _signOut,
                child: const Text('Sign out'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _signIn(SupabaseClient client) async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _message = 'Enter the owner email and password.');
      return;
    }
    setState(() {
      _authBusy = true;
      _message = null;
    });
    try {
      await client.auth.signInWithPassword(email: email, password: password);
    } catch (error) {
      if (mounted) {
        setState(() => _message = 'Sign-in failed: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _authBusy = false);
      }
    }
  }

  Future<void> _signOut() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) {
      return;
    }
    setState(() {
      _authBusy = true;
      _message = null;
    });
    try {
      await client.auth.signOut();
    } catch (error) {
      if (mounted) {
        setState(() => _message = 'Could not sign out: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _authBusy = false);
      }
    }
  }

  Future<void> _syncNow() async {
    setState(() {
      _syncBusy = true;
      _message = null;
    });
    try {
      final service = await ref.read(syncServiceProvider.future);
      if (service == null) {
        throw StateError('Supabase is not initialized.');
      }
      final result = await service.synchronize();
      if (mounted) {
        setState(
          () => _message =
              'Sync complete. ${result.pushed} local rows uploaded and '
              '${result.pulled} remote rows applied.',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _message =
              'Sync failed. Local data is still available; retry to complete: '
              '$error',
        );
      }
    } finally {
      if (mounted) {
        ref.invalidate(partiesProvider);
        ref.invalidate(partyLedgerProvider);
        ref.invalidate(productsProvider);
        ref.invalidate(expensesProvider);
        setState(() => _syncBusy = false);
      }
    }
  }
}

class _SyncInfoCard extends StatelessWidget {
  const _SyncInfoCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.primaryContainer,
      child: const Padding(
        padding: EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.phonelink_lock_outlined),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Local data remains available offline. Sync is manual and '
                'requires an authenticated owner. This installation is '
                'permanently bound to the first owner used for a connected '
                'sync attempt.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncMessageCard extends StatelessWidget {
  const _SyncMessageCard({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }
}
