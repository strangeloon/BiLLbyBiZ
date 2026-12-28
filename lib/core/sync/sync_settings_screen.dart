import 'dart:async';

import 'package:credit_ledger_app/core/sync/supabase_config.dart';
import 'package:credit_ledger_app/core/sync/sync_providers.dart';
import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/features/bills/providers/bill_providers.dart';
import 'package:credit_ledger_app/features/ledger/providers/expense_providers.dart';
import 'package:credit_ledger_app/features/settings/providers/business_settings_provider.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:credit_ledger_app/features/products/providers/product_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum _ManualArchivePurgeScope { olderThanRetention, allArchived }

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
            Icon(Icons.settings_outlined),
            SizedBox(width: 10),
            Text('Settings'),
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
                  const _BusinessSettingsCard(),
                  const SizedBox(height: 20),
                  const _ArchiveRetentionCard(),
                  const SizedBox(height: 20),
                  Text(
                    'Cloud Sync',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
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

class _ArchiveRetentionCard extends ConsumerWidget {
  const _ArchiveRetentionCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(archiveRetentionSettingsProvider);
    return settings.when(
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(18),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (error, stackTrace) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Could not load archive retention settings: $error'),
              TextButton(
                onPressed: () =>
                    ref.invalidate(archiveRetentionSettingsProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (value) => _ArchiveRetentionForm(settings: value),
    );
  }
}

class _ArchiveRetentionForm extends ConsumerStatefulWidget {
  const _ArchiveRetentionForm({required this.settings});

  final ArchiveRetentionSettings settings;

  @override
  ConsumerState<_ArchiveRetentionForm> createState() =>
      _ArchiveRetentionFormState();
}

class _ArchiveRetentionFormState extends ConsumerState<_ArchiveRetentionForm> {
  late bool _autoPurgeEnabled = widget.settings.autoPurgeEnabled;
  late String _retentionUnit = widget.settings.retentionUnit;
  late int _retentionValue = widget.settings.retentionValue;
  late final _valueController = TextEditingController(text: '$_retentionValue');
  bool _saving = false;
  bool _purging = false;
  String? _message;
  bool? _messageIsError;

  @override
  void dispose() {
    _valueController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lastPurge = widget.settings.lastArchivePurgeAt;
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Archived Bills Retention',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Only inactive or archived bills older than the retention '
              'cutoff are purged. Active bills and Khata balances are '
              'left unchanged.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Automatic archive purge'),
              subtitle: const Text('Run when the app opens or resumes.'),
              value: _autoPurgeEnabled,
              onChanged: _saving || _purging
                  ? null
                  : (enabled) => setState(() {
                      _autoPurgeEnabled = enabled;
                      if (enabled && _retentionUnit == 'never') {
                        _retentionUnit = 'months';
                        _retentionValue = 1;
                        _valueController.text = '1';
                      }
                    }),
            ),
            DropdownButtonFormField<String>(
              initialValue: _selectedPreset,
              decoration: const InputDecoration(labelText: 'Retention period'),
              items: const [
                DropdownMenuItem(value: 'off', child: Text('Off')),
                DropdownMenuItem(value: 'daily', child: Text('Daily')),
                DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                DropdownMenuItem(value: 'yearly', child: Text('Yearly')),
                DropdownMenuItem(value: 'custom', child: Text('Custom')),
              ],
              onChanged: _saving || _purging ? null : _selectPreset,
            ),
            if (_selectedPreset == 'custom') ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _valueController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Custom value',
                      ),
                      onChanged: (value) {
                        final parsed = int.tryParse(value);
                        if (parsed != null && parsed > 0) {
                          setState(() => _retentionValue = parsed);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _retentionUnit == 'days'
                          ? 'days'
                          : 'months',
                      decoration: const InputDecoration(labelText: 'Unit'),
                      items: const [
                        DropdownMenuItem(value: 'days', child: Text('Days')),
                        DropdownMenuItem(
                          value: 'months',
                          child: Text('Months'),
                        ),
                      ],
                      onChanged: _saving || _purging
                          ? null
                          : (unit) {
                              if (unit != null) {
                                setState(() => _retentionUnit = unit);
                              }
                            },
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Text(
              lastPurge == null
                  ? 'Last purge: Never'
                  : 'Last purge: ${lastPurge.toLocal().toString().substring(0, 16)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(
                _message!,
                style: TextStyle(
                  color: _messageIsError == true
                      ? Theme.of(context).colorScheme.error
                      : Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving || _purging ? null : _deleteArchivesNow,
                    child: Text(_purging ? 'Deleting…' : 'Delete archives now'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving || _purging ? null : _save,
                    child: Text(_saving ? 'Saving…' : 'Save retention'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String get _selectedPreset {
    if (_retentionUnit == 'never') return 'off';
    if (_retentionUnit == 'days' && _retentionValue == 1) return 'daily';
    if (_retentionUnit == 'months' && _retentionValue == 1) return 'monthly';
    if (_retentionUnit == 'years' && _retentionValue == 1) return 'yearly';
    return 'custom';
  }

  void _selectPreset(String? preset) {
    if (preset == null) return;
    setState(() {
      switch (preset) {
        case 'off':
          _autoPurgeEnabled = false;
          _retentionUnit = 'never';
          _retentionValue = 1;
          break;
        case 'daily':
          _autoPurgeEnabled = true;
          _retentionUnit = 'days';
          _retentionValue = 1;
          break;
        case 'monthly':
          _autoPurgeEnabled = true;
          _retentionUnit = 'months';
          _retentionValue = 1;
          break;
        case 'yearly':
          _autoPurgeEnabled = true;
          _retentionUnit = 'years';
          _retentionValue = 1;
          break;
        case 'custom':
          _autoPurgeEnabled = true;
          if (_retentionUnit != 'days' && _retentionUnit != 'months') {
            _retentionUnit = 'months';
            _retentionValue = 1;
          }
          break;
      }
      _valueController.text = '$_retentionValue';
      _message = null;
    });
  }

  ArchiveRetentionSettings _currentSettings() {
    final value = int.tryParse(_valueController.text);
    if (value == null || value < 1) {
      throw const FormatException(
        'Custom retention must be a positive integer.',
      );
    }
    return ArchiveRetentionSettings(
      autoPurgeEnabled: _autoPurgeEnabled,
      retentionUnit: _retentionUnit,
      retentionValue: value,
      lastArchivePurgeAt: widget.settings.lastArchivePurgeAt,
    );
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _message = null;
      _messageIsError = null;
    });
    try {
      final repository = await ref.read(ledgerRepositoryProvider.future);
      await repository.saveArchiveRetentionSettings(_currentSettings());
      ref.invalidate(archiveRetentionSettingsProvider);
      if (mounted) {
        setState(() {
          _saving = false;
          _message = 'Archive retention settings saved.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _message = 'Could not save archive retention settings: $error';
          _messageIsError = true;
        });
      }
    }
  }

  Future<void> _deleteArchivesNow() async {
    ArchiveRetentionSettings settings;
    try {
      settings = _currentSettings();
    } catch (error) {
      setState(() {
        _message = 'Could not purge archives: $error';
        _messageIsError = true;
      });
      return;
    }
    final retentionDescription = settings.retentionUnit == 'never'
        ? 'all archived bills dated before today'
        : 'archived bills older than ${settings.retentionValue} '
              '${settings.retentionUnit}';
    final scope = await showDialog<_ManualArchivePurgeScope>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete archived bills?'),
        content: Text(
          'Choose whether to purge $retentionDescription or all archived '
          'bills regardless of age. Active bills, stock, and Khata balances '
          'will not be changed. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              _ManualArchivePurgeScope.olderThanRetention,
            ),
            child: const Text('Retention cutoff'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, _ManualArchivePurgeScope.allArchived),
            child: const Text('All archived'),
          ),
        ],
      ),
    );
    if (scope == null || !mounted) return;

    setState(() {
      _purging = true;
      _message = null;
      _messageIsError = null;
    });
    try {
      final repository = await ref.read(ledgerRepositoryProvider.future);
      await repository.saveArchiveRetentionSettings(settings);
      final deletedCount = await repository.purgeArchivedBills(
        manual: true,
        allArchived: scope == _ManualArchivePurgeScope.allArchived,
      );
      if (!mounted) return;
      ref.invalidate(archiveRetentionSettingsProvider);
      try {
        final refreshedBills = await ref.refresh(billsProvider.future);
        final remainingArchivedCount = refreshedBills
            .where((bill) => !bill.isActive)
            .length;
        if (mounted) {
          setState(() {
            _purging = false;
            _message = deletedCount == 0
                ? 'No archived bills matched the selected purge scope. '
                      '$remainingArchivedCount remain.'
                : 'Deleted $deletedCount archived bill(s); '
                      '$remainingArchivedCount remain.';
          });
        }
      } catch (error) {
        if (mounted) {
          setState(() {
            _purging = false;
            _message =
                'Purged $deletedCount archived bill(s), but could not '
                'refresh the Bills list: $error';
            _messageIsError = true;
          });
        }
        return;
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _purging = false;
          _message = 'Could not purge archived bills: $error';
          _messageIsError = true;
        });
      }
    }
  }
}

class _BusinessSettingsCard extends ConsumerWidget {
  const _BusinessSettingsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(businessSettingsProvider);
    return settings.when(
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(18),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (error, stackTrace) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Could not load business details: $error'),
              TextButton(
                onPressed: () => ref.invalidate(businessSettingsProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (value) => _BusinessSettingsForm(settings: value),
    );
  }
}

class _BusinessSettingsForm extends ConsumerStatefulWidget {
  const _BusinessSettingsForm({required this.settings});

  final BusinessSettings settings;

  @override
  ConsumerState<_BusinessSettingsForm> createState() =>
      _BusinessSettingsFormState();
}

class _BusinessSettingsFormState extends ConsumerState<_BusinessSettingsForm> {
  late final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(
    text: widget.settings.name,
  );
  late final _address1Controller = TextEditingController(
    text: widget.settings.addressLine1,
  );
  late final _address2Controller = TextEditingController(
    text: widget.settings.addressLine2,
  );
  late final _stateController = TextEditingController(
    text: widget.settings.stateName,
  );
  late final _stateCodeController = TextEditingController(
    text: widget.settings.stateCode,
  );
  late final _gstinController = TextEditingController(
    text: widget.settings.gstin,
  );
  late final _udyamController = TextEditingController(
    text: widget.settings.udyamNo,
  );
  bool _saving = false;
  String? _message;

  @override
  void dispose() {
    _nameController.dispose();
    _address1Controller.dispose();
    _address2Controller.dispose();
    _stateController.dispose();
    _stateCodeController.dispose();
    _gstinController.dispose();
    _udyamController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Business Invoice Details',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              _field(_nameController, 'Business name', required: true),
              _field(_address1Controller, 'Address line 1'),
              _field(_address2Controller, 'Address line 2'),
              Row(
                children: [
                  Expanded(child: _field(_stateController, 'State')),
                  const SizedBox(width: 10),
                  Expanded(child: _field(_stateCodeController, 'State code')),
                ],
              ),
              _field(_gstinController, 'GSTIN/UIN'),
              _field(_udyamController, 'Udyam number (optional)'),
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_message!),
                ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save business details'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        validator: required
            ? (value) => value?.trim().isNotEmpty == true
                  ? null
                  : '$label is required.'
            : null,
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final repository = await ref.read(ledgerRepositoryProvider.future);
      await repository.saveBusinessSettings(
        BusinessSettings(
          name: _nameController.text,
          addressLine1: _address1Controller.text,
          addressLine2: _address2Controller.text,
          stateName: _stateController.text,
          stateCode: _stateCodeController.text,
          gstin: _gstinController.text,
          udyamNo: _udyamController.text,
        ),
      );
      ref.invalidate(businessSettingsProvider);
      if (mounted) {
        setState(() {
          _saving = false;
          _message = 'Business invoice details saved.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _message = 'Could not save business details: $error';
        });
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
