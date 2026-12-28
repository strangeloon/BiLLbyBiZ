import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/features/bills/providers/bill_providers.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:credit_ledger_app/features/products/providers/product_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

enum PartyFormResult { updated, deleted }

Future<bool> confirmAndDeleteParty(
  BuildContext context,
  WidgetRef ref,
  PartySummary party,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Delete ${party.name}?'),
      content: const Text(
        'Related bills will move to Archived, custom rates will be removed, '
        'and this party’s opening balance and Khata entries will be cleared. '
        'Historical bills remain available in Archived.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;

  try {
    final repository = await ref.read(ledgerRepositoryProvider.future);
    await repository.deleteParty(party.id);
    if (!context.mounted) return false;
    ref.invalidate(partiesProvider);
    ref.invalidate(partyLedgerProvider(party.id));
    ref.invalidate(billsProvider);
    ref.invalidate(productCustomersProvider);
    return true;
  } catch (error) {
    if (!context.mounted) return false;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Could not delete party: $error')));
    return false;
  }
}

class PartyFormSheet extends ConsumerStatefulWidget {
  const PartyFormSheet({required this.party, super.key});

  final PartySummary party;

  @override
  ConsumerState<PartyFormSheet> createState() => _PartyFormSheetState();
}

class _PartyFormSheetState extends ConsumerState<PartyFormSheet> {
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
  late PartyType _type;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final party = widget.party;
    _type = party.type;
    _nameController.text = party.name;
    _phoneController.text = party.phone ?? '';
    _address1Controller.text = party.addressLine1 ?? '';
    _address2Controller.text = party.addressLine2 ?? '';
    _stateController.text = party.stateName ?? '';
    _stateCodeController.text = party.stateCode ?? '';
    _gstinController.text = party.gstin ?? '';
    _udyamController.text = party.udyamNo ?? '';
    _openingBalanceController.text = party.openingBalance.toStringAsFixed(2);
  }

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
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Edit Party',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    onPressed: _saving ? null : _deleteParty,
                    tooltip: 'Delete ${widget.party.name}',
                    icon: const Icon(Icons.delete_outline),
                    color: Theme.of(context).colorScheme.error,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _nameController,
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
                        child: Text(_partyTypeLabel(type)),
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
                  helperText: 'Only changes the starting balance; past bills are unchanged.',
                  prefixIcon: const Icon(Icons.account_balance_outlined),
                ),
                validator: (value) {
                  final amount = double.tryParse(value?.trim() ?? '');
                  if (amount == null || !amount.isFinite) {
                    return 'Enter a valid amount.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined),
                      label: Text(_saving ? 'Saving…' : 'Save party'),
                    ),
                  ),
                ],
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
      await repository.updateParty(
        id: widget.party.id,
        name: _nameController.text,
        phone: _nullableText(_phoneController.text),
        type: _type,
        addressLine1: _nullableText(_address1Controller.text),
        addressLine2: _nullableText(_address2Controller.text),
        stateName: _nullableText(_stateController.text),
        stateCode: _nullableText(_stateCodeController.text),
        gstin: _nullableText(_gstinController.text),
        udyamNo: _nullableText(_udyamController.text),
        openingBalance: double.parse(_openingBalanceController.text.trim()),
      );
      if (mounted) Navigator.of(context).pop(PartyFormResult.updated);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save party: $error')));
    }
  }

  Future<void> _deleteParty() async {
    final deleted = await confirmAndDeleteParty(context, ref, widget.party);
    if (deleted && mounted) {
      Navigator.of(context).pop(PartyFormResult.deleted);
    }
  }

  static String? _nullableText(String value) =>
      value.trim().isEmpty ? null : value.trim();

  static String _partyTypeLabel(PartyType type) => switch (type) {
    PartyType.customer => 'Customer',
    PartyType.supplier => 'Supplier',
    PartyType.both => 'Customer & Supplier',
  };
}
