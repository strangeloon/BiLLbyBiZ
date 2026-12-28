import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/core/formatting/formatters.dart';
import 'package:credit_ledger_app/features/bills/providers/bill_providers.dart';
import 'package:credit_ledger_app/features/parties/presentation/party_form_sheet.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class PartyLedgerDetailScreen extends ConsumerWidget {
  const PartyLedgerDetailScreen({required this.party, super.key});

  final PartySummary party;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentParty =
        ref
            .watch(partiesProvider)
            .asData
            ?.value
            .where((item) => item.id == party.id)
            .firstOrNull ??
        party;
    final ledger = ref.watch(partyLedgerProvider(party.id));
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(currentParty.name),
            if (currentParty.phone?.trim().isNotEmpty == true)
              Text(
                currentParty.phone!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => _editParty(context, ref, currentParty),
            tooltip: 'Edit party',
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            onPressed: () => _deleteParty(context, ref, currentParty),
            tooltip: 'Delete ${currentParty.name}',
            icon: const Icon(Icons.delete_outline),
            color: Theme.of(context).colorScheme.error,
          ),
        ],
      ),
      body: ledger.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _LedgerError(
          message: 'Could not load this ledger.\n$error',
          onRetry: () => ref.invalidate(partyLedgerProvider(party.id)),
        ),
        data: (activities) {
          final balance = activities.isEmpty
              ? currentParty.balance
              : activities.last.runningBalance;
          return Column(
            children: [
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 860),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _CurrentBalanceCard(balance: balance),
                                const SizedBox(height: 24),
                                Text(
                                  'Ledger history',
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Bills and payments, oldest first. Use Bills '
                                  'tab for bill status changes or reversals.',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 14),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (activities.isEmpty)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: _EmptyLedger(),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        sliver: SliverList.separated(
                          itemCount: activities.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) => Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 860),
                              child: _LedgerEntryCard(
                                activity: activities[index],
                                onEdit: activities[index].isManuallyEditable
                                    ? () => _editEntry(
                                        context,
                                        ref,
                                        activities[index],
                                      )
                                    : null,
                                onDelete: activities[index].isManuallyEditable
                                    ? () => _deleteEntry(
                                        context,
                                        ref,
                                        activities[index],
                                        currentParty,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _recordPayment(
                                context,
                                ref,
                                isIncoming: true,
                              ),
                              icon: const Icon(Icons.call_received_rounded),
                              label: const Text('Payment In'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(50),
                                foregroundColor: const Color(0xFF18794E),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _recordPayment(
                                context,
                                ref,
                                isIncoming: false,
                              ),
                              icon: const Icon(Icons.call_made_rounded),
                              label: const Text('Payment Out'),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(50),
                                backgroundColor: const Color(0xFFB42318),
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _editParty(
    BuildContext context,
    WidgetRef ref,
    PartySummary currentParty,
  ) async {
    final result = await showModalBottomSheet<PartyFormResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => PartyFormSheet(party: currentParty),
    );
    if (result == PartyFormResult.deleted && context.mounted) {
      Navigator.of(context).pop();
    } else if (result == PartyFormResult.updated && context.mounted) {
      ref.invalidate(partiesProvider);
      ref.invalidate(partyLedgerProvider(party.id));
      ref.invalidate(billsProvider);
    }
  }

  Future<void> _deleteParty(
    BuildContext context,
    WidgetRef ref,
    PartySummary currentParty,
  ) async {
    final deleted = await confirmAndDeleteParty(context, ref, currentParty);
    if (deleted && context.mounted) Navigator.of(context).pop();
  }

  Future<void> _editEntry(
    BuildContext context,
    WidgetRef ref,
    LedgerActivity activity,
  ) async {
    final edited = await showDialog<_LedgerEntryEdit>(
      context: context,
      builder: (context) => _LedgerEntryEditDialog(activity: activity),
    );
    if (edited == null || activity.id == null) return;
    try {
      final repository = await ref.read(ledgerRepositoryProvider.future);
      await repository.updateManualLedgerEntry(
        entryId: activity.id!,
        partyId: party.id,
        amount: edited.amount,
        entryDate: edited.date,
        notes: edited.notes,
      );
      ref.invalidate(partyLedgerProvider(party.id));
      ref.invalidate(partiesProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Ledger entry updated.')));
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update ledger entry: $error')),
      );
    }
  }

  Future<void> _deleteEntry(
    BuildContext context,
    WidgetRef ref,
    LedgerActivity activity,
    PartySummary currentParty,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete ledger entry?'),
        content: Text(
          'This will remove ${formatCurrency(activity.amount)} from '
          '${currentParty.name}’s manual ledger history and recalculate the '
          'live balance. Bill entries cannot be deleted here.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete entry'),
          ),
        ],
      ),
    );
    if (confirmed != true || activity.id == null) return;
    try {
      final repository = await ref.read(ledgerRepositoryProvider.future);
      await repository.deleteManualLedgerEntry(
        entryId: activity.id!,
        partyId: party.id,
      );
      ref.invalidate(partyLedgerProvider(party.id));
      ref.invalidate(partiesProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Ledger entry deleted.')));
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete ledger entry: $error')),
      );
    }
  }

  Future<void> _recordPayment(
    BuildContext context,
    WidgetRef ref, {
    required bool isIncoming,
  }) async {
    final payment = await showDialog<_PaymentInput>(
      context: context,
      builder: (context) => _PaymentDialog(isIncoming: isIncoming),
    );
    if (payment == null) return;
    try {
      final repository = await ref.read(ledgerRepositoryProvider.future);
      if (isIncoming) {
        await repository.recordPaymentIn(
          partyId: party.id,
          amount: payment.amount,
          notes: payment.notes,
        );
      } else {
        await repository.recordPaymentOut(
          partyId: party.id,
          amount: payment.amount,
          notes: payment.notes,
        );
      }
      ref.invalidate(partyLedgerProvider(party.id));
      ref.invalidate(partiesProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isIncoming ? 'Payment received.' : 'Payment recorded.',
            ),
          ),
        );
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not record payment: $error')),
      );
    }
  }
}

class _CurrentBalanceCard extends StatelessWidget {
  const _CurrentBalanceCard({required this.balance});

  final double balance;

  @override
  Widget build(BuildContext context) {
    final owesUs = balance > 0;
    final owesThem = balance < 0;
    final color = owesUs
        ? const Color(0xFF18794E)
        : owesThem
        ? const Color(0xFFB42318)
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final title = owesUs
        ? 'You Will Get'
        : owesThem
        ? 'You Will Give'
        : 'Settled';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CURRENT BALANCE',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              letterSpacing: 1,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: color),
          ),
          const SizedBox(height: 2),
          Text(
            formatCurrency(balance.abs()),
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(color: color, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

enum _LedgerEntryAction { edit, delete }

class _LedgerEntryCard extends StatelessWidget {
  const _LedgerEntryCard({required this.activity, this.onEdit, this.onDelete});

  final LedgerActivity activity;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final title = switch (activity.entryType) {
      'receivable_sale' => 'Order bill',
      'payable_purchase' => 'Purchase bill',
      'payment_in' => 'Payment received',
      'payment_out' => 'Payment sent',
      'expense' => 'Expense',
      _ => activity.entryType,
    };
    final positive = switch (activity.entryType) {
      'receivable_sale' || 'payment_in' => true,
      'payable_purchase' || 'payment_out' => false,
      _ => null,
    };
    final amountColor = positive == null
        ? Theme.of(context).colorScheme.onSurface
        : positive
        ? const Color(0xFF18794E)
        : const Color(0xFFB42318);
    final time = DateFormat.jm().format(activity.createdAt.toLocal());

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: amountColor.withValues(alpha: .1),
                  foregroundColor: amountColor,
                  child: Icon(_entryIcon(activity.entryType), size: 19),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          if (activity.billNumber != null)
                            '#${activity.billNumber}',
                          formatDate(activity.createdAt.toLocal()),
                          time,
                        ].join(' · '),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${positive == true
                      ? '+'
                      : positive == false
                      ? '−'
                      : ''}${formatCurrency(activity.amount)}',
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: amountColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (activity.isManuallyEditable)
                  PopupMenuButton<_LedgerEntryAction>(
                    tooltip: 'Ledger entry actions',
                    onSelected: (action) {
                      if (action == _LedgerEntryAction.edit) {
                        onEdit?.call();
                      } else {
                        onDelete?.call();
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: _LedgerEntryAction.edit,
                        child: Text('Edit entry'),
                      ),
                      PopupMenuItem(
                        value: _LedgerEntryAction.delete,
                        child: Text('Delete entry'),
                      ),
                    ],
                  ),
              ],
            ),
            if (activity.notes?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 10),
              Text(
                activity.notes!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const Divider(height: 20),
            Row(
              children: [
                Icon(
                  Icons.account_balance_outlined,
                  size: 16,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  'Running balance',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Text(
                  activity.runningBalance == 0
                      ? 'Settled'
                      : activity.runningBalance > 0
                      ? 'Get ${formatCurrency(activity.runningBalance)}'
                      : 'Give ${formatCurrency(activity.runningBalance.abs())}',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: activity.runningBalance > 0
                        ? const Color(0xFF18794E)
                        : activity.runningBalance < 0
                        ? const Color(0xFFB42318)
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _entryIcon(String type) => switch (type) {
    'receivable_sale' => Icons.receipt_long_outlined,
    'payable_purchase' => Icons.shopping_bag_outlined,
    'payment_in' => Icons.call_received_rounded,
    'payment_out' => Icons.call_made_rounded,
    'expense' => Icons.payments_outlined,
    _ => Icons.swap_horiz_rounded,
  };
}

class _EmptyLedger extends StatelessWidget {
  const _EmptyLedger();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 44,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            const Text('No bills or payments recorded yet.'),
          ],
        ),
      ),
    );
  }
}

class _LedgerError extends StatelessWidget {
  const _LedgerError({required this.message, required this.onRetry});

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
            FilledButton.tonal(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class _PaymentInput {
  const _PaymentInput({required this.amount, this.notes});

  final double amount;
  final String? notes;
}

class _LedgerEntryEdit {
  const _LedgerEntryEdit({
    required this.amount,
    required this.date,
    this.notes,
  });

  final double amount;
  final DateTime date;
  final String? notes;
}

class _LedgerEntryEditDialog extends StatefulWidget {
  const _LedgerEntryEditDialog({required this.activity});

  final LedgerActivity activity;

  @override
  State<_LedgerEntryEditDialog> createState() => _LedgerEntryEditDialogState();
}

class _LedgerEntryEditDialogState extends State<_LedgerEntryEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _notesController;
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.activity.amount.toStringAsFixed(2),
    );
    _notesController = TextEditingController(text: widget.activity.notes ?? '');
    _date = widget.activity.createdAt.toLocal();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit manual ledger entry'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _amountController,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixIcon: Icon(Icons.currency_rupee_rounded),
              ),
              validator: (value) {
                final amount = double.tryParse(value?.trim() ?? '');
                if (amount == null || !amount.isFinite || amount <= 0) {
                  return 'Enter an amount greater than zero.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(DateFormat('dd-MMM-yyyy').format(_date)),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesController,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
              maxLines: 2,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              _LedgerEntryEdit(
                amount: double.parse(_amountController.text.trim()),
                date: _date,
                notes: _notesController.text.trim().isEmpty
                    ? null
                    : _notesController.text.trim(),
              ),
            );
          },
          child: const Text('Save changes'),
        ),
      ],
    );
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date != null) setState(() => _date = date);
  }
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.isIncoming});

  final bool isIncoming;

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final action = widget.isIncoming ? 'Payment In' : 'Payment Out';
    return AlertDialog(
      title: Text(action),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _amountController,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixIcon: Icon(Icons.currency_rupee_rounded),
              ),
              validator: (value) {
                final amount = double.tryParse(value?.trim() ?? '');
                if (amount == null || !amount.isFinite || amount <= 0) {
                  return 'Enter an amount greater than zero.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
              maxLines: 2,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(
              _PaymentInput(
                amount: double.parse(_amountController.text.trim()),
                notes: _notesController.text.trim().isEmpty
                    ? null
                    : _notesController.text.trim(),
              ),
            );
          },
          child: const Text('Save payment'),
        ),
      ],
    );
  }
}
