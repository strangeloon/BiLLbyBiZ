import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/core/formatting/formatters.dart';
import 'package:credit_ledger_app/features/bills/providers/bill_providers.dart';
import 'package:credit_ledger_app/features/parties/presentation/party_form_sheet.dart';
import 'package:credit_ledger_app/features/parties/presentation/party_ledger_detail_screen.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

enum _PartyFilter { all, owesMe, iOwe }

class PartiesDashboardScreen extends ConsumerStatefulWidget {
  const PartiesDashboardScreen({super.key});

  @override
  ConsumerState<PartiesDashboardScreen> createState() =>
      _PartiesDashboardScreenState();
}

class _PartiesDashboardScreenState
    extends ConsumerState<PartiesDashboardScreen> {
  _PartyFilter _filter = _PartyFilter.all;

  @override
  Widget build(BuildContext context) {
    final parties = ref.watch(partiesProvider);
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: const Row(
          children: [
            Icon(Icons.account_balance_wallet_outlined),
            SizedBox(width: 10),
            Text('Khata'),
          ],
        ),
      ),
      body: parties.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _LoadError(
          message: 'Could not load parties.\n$error',
          onRetry: () => ref.invalidate(partiesProvider),
        ),
        data: (allParties) {
          final receivables = allParties
              .where((party) => party.balance > 0)
              .fold<double>(0, (total, party) => total + party.balance);
          final payables = allParties
              .where((party) => party.balance < 0)
              .fold<double>(0, (total, party) => total - party.balance);
          final filteredParties = allParties.where((party) {
            return switch (_filter) {
              _PartyFilter.all => true,
              _PartyFilter.owesMe => party.balance > 0,
              _PartyFilter.iOwe => party.balance < 0,
            };
          }).toList();

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(partiesProvider);
              await ref.read(partiesProvider.future);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your business at a glance',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: _SummaryCard(
                                  title: 'You Will Get',
                                  subtitle: 'Receivables',
                                  amount: receivables,
                                  icon: Icons.south_west_rounded,
                                  color: const Color(0xFF18794E),
                                  background: const Color(0xFFEAF6EE),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _SummaryCard(
                                  title: 'You Will Give',
                                  subtitle: 'Payables',
                                  amount: payables,
                                  icon: Icons.north_east_rounded,
                                  color: const Color(0xFFB42318),
                                  background: const Color(0xFFFEF0EE),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: _showAddParty,
                              icon: const Icon(Icons.add),
                              label: const Text('Add Customer / Supplier'),
                              style: FilledButton.styleFrom(
                                backgroundColor: colors.primary,
                                foregroundColor: colors.onPrimary,
                                minimumSize: const Size.fromHeight(50),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'Parties',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            children: [
                              _FilterChip(
                                label: 'All',
                                selected: _filter == _PartyFilter.all,
                                onSelected: () => _select(_PartyFilter.all),
                              ),
                              _FilterChip(
                                label: 'Owes Me',
                                selected: _filter == _PartyFilter.owesMe,
                                onSelected: () => _select(_PartyFilter.owesMe),
                              ),
                              _FilterChip(
                                label: 'I Owe',
                                selected: _filter == _PartyFilter.iOwe,
                                onSelected: () => _select(_PartyFilter.iOwe),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (filteredParties.isEmpty)
                            _EmptyParties(
                              hasParties: allParties.isNotEmpty,
                              filter: _filter,
                            )
                          else
                            ...filteredParties.map(
                              (party) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _PartyCard(
                                  party: party,
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (context) =>
                                          PartyLedgerDetailScreen(party: party),
                                    ),
                                  ),
                                  onEdit: () => _showEditParty(party),
                                  onDelete: () => _deleteParty(party),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _select(_PartyFilter filter) {
    setState(() => _filter = filter);
  }

  Future<void> _showAddParty() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => const _AddPartySheet(),
    );
    if (created == true && mounted) {
      ref.invalidate(partiesProvider);
      ref.invalidate(billsProvider);
    }
  }

  Future<void> _showEditParty(PartySummary party) async {
    final result = await showModalBottomSheet<PartyFormResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => PartyFormSheet(party: party),
    );
    if (result != null && mounted) {
      ref.invalidate(partiesProvider);
      ref.invalidate(billsProvider);
    }
  }

  Future<void> _deleteParty(PartySummary party) async {
    await confirmAndDeleteParty(context, ref, party);
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.icon,
    required this.color,
    required this.background,
  });

  final String title;
  final String subtitle;
  final double amount;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 142),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: color.withValues(alpha: .8)),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatCurrency(amount),
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(color: color, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    );
  }
}

class _PartyCard extends StatelessWidget {
  const _PartyCard({
    required this.party,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final PartySummary party;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final owesUs = party.balance > 0;
    final owesThem = party.balance < 0;
    final balanceColor = owesUs
        ? const Color(0xFF18794E)
        : owesThem
        ? const Color(0xFFB42318)
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final amountLabel = owesUs
        ? 'Owes you'
        : owesThem
        ? 'You owe'
        : 'Settled';
    final amount = formatCurrency(party.balance.abs());

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                foregroundColor: Theme.of(context)
                    .colorScheme
                    .onPrimaryContainer,
                child: Text(
                  party.name.trim().isEmpty
                      ? '?'
                      : party.name.trim()[0].toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      party.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      party.phone?.trim().isNotEmpty == true
                          ? party.phone!
                          : party.type.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    amountLabel,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: balanceColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    amount,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: balanceColor,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              IconButton(
                onPressed: onEdit,
                tooltip: 'Edit ${party.name}',
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                onPressed: onDelete,
                tooltip: 'Delete ${party.name}',
                icon: const Icon(Icons.delete_outline),
                color: Theme.of(context).colorScheme.error,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyParties extends StatelessWidget {
  const _EmptyParties({required this.hasParties, required this.filter});

  final bool hasParties;
  final _PartyFilter filter;

  @override
  Widget build(BuildContext context) {
    final message = hasParties
        ? filter == _PartyFilter.owesMe
              ? 'No parties currently owe you.'
              : 'You do not currently owe any parties.'
        : 'Add your first customer or supplier to get started.';
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.groups_2_outlined,
            size: 44,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 40),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddPartySheet extends ConsumerStatefulWidget {
  const _AddPartySheet();

  @override
  ConsumerState<_AddPartySheet> createState() => _AddPartySheetState();
}

class _AddPartySheetState extends ConsumerState<_AddPartySheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _address1Controller = TextEditingController();
  final _address2Controller = TextEditingController();
  final _stateController = TextEditingController();
  final _stateCodeController = TextEditingController();
  final _gstinController = TextEditingController();
  final _udyamController = TextEditingController();
  final _openingBalanceController = TextEditingController(text: '0');
  PartyType _type = PartyType.customer;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _address1Controller.dispose();
    _address2Controller.dispose();
    _stateController.dispose();
    _stateCodeController.dispose();
    _gstinController.dispose();
    _udyamController.dispose();
    _openingBalanceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final openingLabel = switch (_type) {
      PartyType.customer => 'Opening amount they owe you',
      PartyType.supplier => 'Opening amount you owe them',
      PartyType.both => 'Opening balance (+ they owe you, − you owe them)',
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Add Customer / Supplier',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a name.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone (optional)',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _address1Controller,
                decoration: const InputDecoration(labelText: 'Address line 1'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _address2Controller,
                decoration: const InputDecoration(labelText: 'Address line 2'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _stateController,
                      decoration: const InputDecoration(labelText: 'State'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _stateCodeController,
                      decoration: const InputDecoration(
                        labelText: 'State code',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _gstinController,
                decoration: const InputDecoration(labelText: 'GSTIN/UIN'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _udyamController,
                decoration: const InputDecoration(
                  labelText: 'Udyam number (optional)',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<PartyType>(
                initialValue: _type,
                decoration: const InputDecoration(
                  labelText: 'Party type',
                  prefixIcon: Icon(Icons.category_outlined),
                ),
                items: PartyType.values
                    .map(
                      (type) => DropdownMenuItem(
                        value: type,
                        child: Text(type.label),
                      ),
                    )
                    .toList(),
                onChanged: (type) {
                  if (type != null) setState(() => _type = type);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _openingBalanceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Opening balance',
                  helperText: openingLabel,
                  prefixIcon: const Icon(Icons.account_balance_outlined),
                ),
                validator: (value) {
                  final amount = double.tryParse(value?.trim() ?? '');
                  if (amount == null || !amount.isFinite) {
                    return 'Enter a valid amount.';
                  }
                  if (_type != PartyType.both && amount < 0) {
                    return 'Enter a nonnegative amount.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.person_add_alt_1),
                  label: Text(_saving ? 'Saving…' : 'Save party'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final repository = await ref.read(ledgerRepositoryProvider.future);
      var openingBalance = double.parse(_openingBalanceController.text.trim());
      if (_type == PartyType.supplier) openingBalance = -openingBalance;
      await repository.createParty(
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        addressLine1: _nullableText(_address1Controller.text),
        addressLine2: _nullableText(_address2Controller.text),
        stateName: _nullableText(_stateController.text),
        stateCode: _nullableText(_stateCodeController.text),
        gstin: _nullableText(_gstinController.text),
        udyamNo: _nullableText(_udyamController.text),
        type: _type,
        openingBalance: openingBalance,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save party: $error')));
    }
  }
}

String? _nullableText(String value) =>
    value.trim().isEmpty ? null : value.trim();

extension on PartyType {
  String get label => switch (this) {
    PartyType.customer => 'Customer',
    PartyType.supplier => 'Supplier',
    PartyType.both => 'Customer & Supplier',
  };
}
