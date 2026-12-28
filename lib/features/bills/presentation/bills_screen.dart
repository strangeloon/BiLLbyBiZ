import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/core/formatting/formatters.dart';
import 'package:credit_ledger_app/features/bills/data/bill_invoice_service.dart';
import 'package:credit_ledger_app/features/bills/presentation/bill_creation_screen.dart';
import 'package:credit_ledger_app/features/bills/presentation/bill_preview_screen.dart';
import 'package:credit_ledger_app/features/bills/providers/bill_providers.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:credit_ledger_app/features/products/providers/product_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class BillsScreen extends StatelessWidget {
  const BillsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Builder(
        builder: (context) {
          final tabs = DefaultTabController.of(context);
          return Scaffold(
            appBar: AppBar(
              title: AnimatedBuilder(
                animation: tabs,
                builder: (context, _) =>
                    Text(tabs.index == 0 ? 'Create Bill' : 'Bills List'),
              ),
              bottom: const TabBar(
                tabs: [
                  Tab(text: 'Create'),
                  Tab(text: 'All Bills'),
                ],
              ),
            ),
            body: const TabBarView(
              children: [BillCreationScreen(embedded: true), BillsListScreen()],
            ),
          );
        },
      ),
    );
  }
}

class BillsListScreen extends ConsumerStatefulWidget {
  const BillsListScreen({super.key});

  @override
  ConsumerState<BillsListScreen> createState() => _BillsListScreenState();
}

class _BillsListScreenState extends ConsumerState<BillsListScreen> {
  final _searchController = TextEditingController();
  String _filter = 'All';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bills = ref.watch(billsProvider);
    return bills.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => _BillsError(
        error: error,
        onRetry: () => ref.invalidate(billsProvider),
      ),
      data: (items) {
        final search = _searchController.text.trim().toLowerCase();
        final filtered = items.where((bill) {
          final matchesArchive = _filter == 'Archived'
              ? !bill.isActive
              : bill.isActive;
          if (!matchesArchive) {
            return false;
          }
          final matchesSearch =
              search.isEmpty ||
              bill.billNumber.toLowerCase().contains(search) ||
              bill.partyName.toLowerCase().contains(search);
          final matchesFilter = switch (_filter) {
            'Order' => bill.type == BillType.order,
            'Purchase' => bill.type == BillType.purchase,
            'Unpaid' => bill.status == 'unpaid',
            'Paid' => bill.status == 'paid',
            'Partial' => bill.status == 'partially_paid',
            _ => true,
          };
          return matchesSearch && matchesFilter;
        }).toList();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search bill number or party',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close),
                        ),
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            SizedBox(
              height: 48,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                children: [
                  for (final filter in const [
                    'All',
                    'Order',
                    'Purchase',
                    'Unpaid',
                    'Paid',
                    'Partial',
                    'Archived',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(filter),
                        selected: _filter == filter,
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          items.isEmpty
                              ? 'No bills yet. Create a bill to see it here.'
                              : 'No bills match your search or filter.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () async {
                        ref.invalidate(billsProvider);
                        await ref.read(billsProvider.future);
                      },
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final bill = filtered[index];
                          return _BillListTile(
                            bill: bill,
                            onTap: () => _openBill(bill),
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openBill(BillRecord bill) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _BillDetailsSheet(bill: bill),
    );
    if (!mounted || action == null) {
      return;
    }
    switch (action) {
      case 'pdf':
        await _showPdf(bill);
        return;
      case 'paid':
        await _markPaid(bill);
        return;
      case 'unpaid':
        await _markUnpaid(bill);
        return;
      case 'partial':
        await _recordPartialPayment(bill);
        return;
      case 'edit':
        await _editBill(bill);
        return;
      case 'delete':
        await _deleteBill(bill);
        return;
    }
  }

  Future<void> _showPdf(BillRecord bill) async {
    try {
      final file = await _invoiceServiceForBill(bill);
      if (!mounted) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => BillPreviewScreen(
            invoice: file.$1,
            pdfBytes: file.$2.bytes,
            filePath: file.$2.path,
          ),
        ),
      );
    } catch (error) {
      _showMessage('Could not open the bill PDF: $error');
    }
  }

  Future<(BillInvoiceData, SavedInvoiceFile)> _invoiceServiceForBill(
    BillRecord bill,
  ) async {
    final settings = await (await _repository()).businessSettings();
    final invoice = BillInvoiceData(
      billNumber: bill.billNumber,
      billType: bill.type.name,
      billDate: bill.billDate,
      partyName: bill.partyName,
      partyPhone: bill.partyPhone,
      partyAddressLine1: bill.partyAddressLine1,
      partyAddressLine2: bill.partyAddressLine2,
      partyStateName: bill.partyStateName,
      partyStateCode: bill.partyStateCode,
      partyGstin: bill.partyGstin,
      partyUdyamNo: bill.partyUdyamNo,
      seller: BillInvoiceSeller(
        name: settings.name,
        addressLine1: settings.addressLine1,
        addressLine2: settings.addressLine2,
        stateName: settings.stateName,
        stateCode: settings.stateCode,
        gstin: settings.gstin,
        udyamNo: settings.udyamNo,
      ),
      lines: bill.lines
          .map(
            (line) => BillInvoiceLine(
              name: line.productName,
              sku: line.sku,
              hsnCode: line.hsnCode,
              unit: line.unit,
              quantity: line.quantity,
              unitPrice: line.unitPrice,
              lineTotal: line.lineTotal,
              gstRate: line.gstRate,
              discountPercent: line.discPct,
            ),
          )
          .toList(),
      totalAmount: bill.totalAmount,
      paidAmount: bill.paidAmount,
      deliveryNote: bill.deliveryNote,
      paymentTerms: bill.paymentTerms,
      supplierRef: bill.supplierRef,
      otherRef: bill.otherRef,
      buyerOrderNo: bill.buyerOrderNo,
      buyerOrderDate: bill.buyerOrderDate,
      despatchDocNo: bill.despatchDocNo,
      deliveryNoteDate: bill.deliveryNoteDate,
      despatchedThrough: bill.despatchedThrough,
      destination: bill.destination,
      termsOfDelivery: bill.termsOfDelivery,
      subtotal: bill.subtotal,
      cgstAmount: bill.cgstAmount,
      sgstAmount: bill.sgstAmount,
      roundOff: bill.roundOff,
      totalQuantity: bill.totalQuantity,
    );
    return (invoice, await BillInvoiceService().createAndSave(invoice));
  }

  Future<void> _markPaid(BillRecord bill) async {
    final payment = await _showPaymentDialog(
      title: 'Mark as paid',
      maximum: bill.balanceDue,
      initialAmount: bill.balanceDue,
      showAmount: false,
    );
    if (payment == null) {
      return;
    }
    await _runBillAction(
      bill,
      () => _repository().then(
        (repository) =>
            repository.markBillPaid(bill.id, payment.date, payment.mode),
      ),
      'Bill marked as paid.',
    );
  }

  Future<void> _markUnpaid(BillRecord bill) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mark as unpaid?'),
        content: Text(
          'This removes ${formatCurrency(bill.paidAmount)} of linked payments '
          'from ${bill.partyName}’s khata and restores the full bill balance.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mark unpaid'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await _runBillAction(
      bill,
      () => _repository().then(
        (repository) => repository.markBillUnpaid(bill.id),
      ),
      'Bill marked as unpaid.',
    );
  }

  Future<void> _recordPartialPayment(BillRecord bill) async {
    final payment = await _showPaymentDialog(
      title: 'Record partial payment',
      maximum: bill.balanceDue,
      initialAmount: bill.balanceDue / 2,
      showAmount: true,
    );
    if (payment == null) {
      return;
    }
    await _runBillAction(
      bill,
      () => _repository().then(
        (repository) => repository.recordBillPayment(
          billId: bill.id,
          amount: payment.amount,
          paymentDate: payment.date,
          mode: payment.mode,
        ),
      ),
      'Payment recorded.',
    );
  }

  Future<_PaymentInput?> _showPaymentDialog({
    required String title,
    required double maximum,
    required double initialAmount,
    required bool showAmount,
  }) {
    return showDialog<_PaymentInput>(
      context: context,
      builder: (context) => _PaymentDialog(
        title: title,
        maximum: maximum,
        initialAmount: initialAmount,
        showAmount: showAmount,
      ),
    );
  }

  Future<void> _editBill(BillRecord bill) async {
    final parties = ref.read(partiesProvider).asData?.value ?? [];
    late final List<ProductRecord> products;
    try {
      products = await ref.read(productsProvider.future);
    } catch (error) {
      _showMessage('Could not load products for editing: $error');
      return;
    }
    if (!mounted) {
      return;
    }
    final edited = await showModalBottomSheet<_BillEditInput>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _EditBillDialog(
        bill: bill,
        products: products,
        parties: parties
            .where(
              (party) => bill.type == BillType.order
                  ? party.type != PartyType.supplier
                  : party.type != PartyType.customer,
            )
            .toList(),
      ),
    );
    if (edited == null) {
      return;
    }
    await _runBillAction(
      bill,
      () => _repository().then(
        (repository) => repository.updateBill(
          billId: bill.id,
          billNumber: edited.number,
          billDate: edited.date,
          partyId: edited.partyId,
          lines: edited.lines,
        ),
      ),
      'Bill details updated.',
    );
    ref.invalidate(partyLedgerProvider(edited.partyId));
  }

  Future<void> _deleteBill(BillRecord bill) async {
    final stockConsequences = _stockConsequences(bill);
    final balance = bill.balanceDue;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete bill?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This will ${bill.type == BillType.order ? 'restore' : 'remove'} '
              '${stockConsequences.$1} from stock.',
            ),
            const SizedBox(height: 10),
            Text(
              'It will reverse ${formatCurrency(balance)} in '
              '${bill.partyName}’s khata (the bill’s remaining balance).',
            ),
            if (stockConsequences.$2)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'Warning: reversing this purchase will make at least one '
                  'product stock negative.',
                ),
              ),
            const SizedBox(height: 10),
            const Text(
              'This bill and its linked payment history will be hidden.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete bill'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await _runBillAction(
      bill,
      () => _repository().then(
        (repository) => repository.deleteBillAndReverse(bill.id),
      ),
      'Bill deleted and stock/khata reversed.',
    );
  }

  (String, bool) _stockConsequences(BillRecord bill) {
    final byProduct = <int, List<BillItemRecord>>{};
    for (final line in bill.lines) {
      byProduct.putIfAbsent(line.productId, () => []).add(line);
    }
    final parts = <String>[];
    var negative = false;
    for (final productLines in byProduct.values) {
      final first = productLines.first;
      final quantity = productLines.fold<double>(
        0,
        (total, line) => total + line.quantity,
      );
      final movement = bill.type == BillType.order ? quantity : -quantity;
      if (first.currentStock + movement < 0) {
        negative = true;
      }
      parts.add(
        '${_formatQuantity(quantity)} ${first.unit} of ${first.productName}',
      );
    }
    return (parts.join(', '), negative);
  }

  Future<void> _runBillAction<T>(
    BillRecord bill,
    Future<T> Function() action,
    String successMessage,
  ) async {
    try {
      final result = await action();
      ref.invalidate(billsProvider);
      ref.invalidate(productsProvider);
      ref.invalidate(partiesProvider);
      ref.invalidate(partyLedgerProvider(bill.partyId));
      final hasNegativeStock =
          result is BillDeletionResult && result.hadNegativeStock ||
          result is SavedBill && result.hasNegativeStock;
      if (hasNegativeStock) {
        _showMessage(
          '$successMessage Warning: at least one product now has negative stock.',
        );
      } else {
        _showMessage(successMessage);
      }
    } catch (error) {
      _showMessage('Could not update the bill: $error');
    }
  }

  Future<LedgerRepository> _repository() async {
    return ref.read(ledgerRepositoryProvider.future);
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _BillListTile extends StatelessWidget {
  const _BillListTile({required this.bill, required this.onTap});

  final BillRecord bill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      bill.billNumber,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  _BillBadge(
                    label: bill.type == BillType.order ? 'Order' : 'Purchase',
                    color: bill.type == BillType.order
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.tertiary,
                  ),
                  const SizedBox(width: 6),
                  if (!bill.isActive) ...[
                    _BillBadge(
                      label: 'Archived',
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 6),
                  ],
                  _StatusChip(status: bill.status),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                bill.partyName,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 3),
              Text(
                formatDate(bill.billDate),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Divider(height: 18),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  _MoneyLabel(label: 'Total', amount: bill.totalAmount),
                  _MoneyLabel(label: 'Paid', amount: bill.paidAmount),
                  _MoneyLabel(label: 'Due', amount: bill.balanceDue),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BillDetailsSheet extends StatelessWidget {
  const _BillDetailsSheet({required this.bill});

  final BillRecord bill;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    bill.billNumber,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                _StatusChip(status: bill.status),
              ],
            ),
            const SizedBox(height: 6),
            Text('${bill.partyName} · ${formatDate(bill.billDate)}'),
            const SizedBox(height: 8),
            for (final line in bill.lines)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(line.productName),
                subtitle: Text(
                  '${_formatQuantity(line.quantity)} ${line.unit} × '
                  '${formatCurrency(line.unitPrice)}',
                ),
                trailing: Text(formatCurrency(line.lineTotal)),
              ),
            const Divider(),
            _MoneyLabel(label: 'Total', amount: bill.totalAmount),
            const SizedBox(height: 6),
            _MoneyLabel(label: 'Paid', amount: bill.paidAmount),
            const SizedBox(height: 6),
            _MoneyLabel(label: 'Balance due', amount: bill.balanceDue),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.pop(context, 'pdf'),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('View / Share PDF'),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (bill.isActive && bill.status != 'paid')
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context, 'paid'),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Mark as Paid'),
                  ),
                if (bill.isActive && bill.paidAmount > 0)
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context, 'unpaid'),
                    icon: const Icon(Icons.undo),
                    label: const Text('Mark as Unpaid'),
                  ),
                if (bill.isActive && bill.balanceDue > 0)
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context, 'partial'),
                    icon: const Icon(Icons.payments_outlined),
                    label: const Text('Record Partial Payment'),
                  ),
                if (bill.isActive) ...[
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context, 'edit'),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit Bill'),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    onPressed: () => Navigator.pop(context, 'delete'),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete Bill'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({
    required this.title,
    required this.maximum,
    required this.initialAmount,
    required this.showAmount,
  });

  final String title;
  final double maximum;
  final double initialAmount;
  final bool showAmount;

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  late final TextEditingController _amountController;
  DateTime _date = DateTime.now();
  String _mode = 'Cash';
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.initialAmount.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.showAmount) ...[
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Payment amount',
                helperText: 'Remaining: ${formatCurrency(widget.maximum)}',
              ),
            ),
            const SizedBox(height: 12),
          ],
          DropdownButtonFormField<String>(
            initialValue: _mode,
            decoration: const InputDecoration(labelText: 'Payment mode'),
            items: const [
              DropdownMenuItem(value: 'Cash', child: Text('Cash')),
              DropdownMenuItem(
                value: 'Bank transfer',
                child: Text('Bank transfer'),
              ),
              DropdownMenuItem(value: 'UPI', child: Text('UPI')),
              DropdownMenuItem(value: 'Cheque', child: Text('Cheque')),
            ],
            onChanged: (value) {
              if (value != null) {
                setState(() => _mode = value);
              }
            },
          ),
          const SizedBox(height: 8),
          if (_error != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(DateFormat.yMMMd().format(_date)),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final amount = widget.showAmount
                ? double.tryParse(_amountController.text.trim())
                : widget.maximum;
            if (amount == null || !amount.isFinite || amount <= 0) {
              setState(() => _error = 'Enter a valid payment amount.');
              return;
            }
            if (amount > widget.maximum) {
              setState(
                () => _error =
                    'Payment cannot exceed ${formatCurrency(widget.maximum)}.',
              );
              return;
            }
            Navigator.pop(
              context,
              _PaymentInput(amount: amount, date: _date, mode: _mode),
            );
          },
          child: const Text('Save payment'),
        ),
      ],
    );
  }

  Future<void> _pickDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (selected != null) {
      setState(() => _date = selected);
    }
  }
}

class _EditBillDialog extends StatefulWidget {
  const _EditBillDialog({
    required this.bill,
    required this.parties,
    required this.products,
  });

  final BillRecord bill;
  final List<PartySummary> parties;
  final List<ProductRecord> products;

  @override
  State<_EditBillDialog> createState() => _EditBillDialogState();
}

class _EditBillDialogState extends State<_EditBillDialog> {
  late final TextEditingController _numberController;
  late final List<_EditableBillLine> _lines;
  late DateTime _date;
  late int _partyId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _numberController = TextEditingController(text: widget.bill.billNumber);
    _lines = widget.bill.lines
        .map(
          (line) => _EditableBillLine(
            productId: line.productId,
            quantity: line.quantity,
            unitPrice: line.unitPrice,
            hsnCode: line.hsnCode,
            gstRate: line.gstRate,
            discPct: line.discPct,
          ),
        )
        .toList();
    _date = widget.bill.billDate.toLocal();
    _partyId = widget.bill.partyId;
  }

  @override
  void dispose() {
    _numberController.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.parties.any((party) => party.id == _partyId)
        ? widget.parties
        : [
            ...widget.parties,
            PartySummary(
              id: widget.bill.partyId,
              name: widget.bill.partyName,
              phone: widget.bill.partyPhone,
              type: widget.bill.type == BillType.order
                  ? PartyType.customer
                  : PartyType.supplier,
              balance: 0,
            ),
          ];
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 720,
            maxHeight: MediaQuery.sizeOf(context).height * .9,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Edit bill',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Update invoice details and items',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close edit bill',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Divider(height: 1, color: colors.outlineVariant),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(top: 14, bottom: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: _numberController,
                        decoration: const InputDecoration(
                          labelText: 'Bill number',
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue: _partyId,
                        decoration: const InputDecoration(labelText: 'Party'),
                        items: options
                            .map(
                              (party) => DropdownMenuItem(
                                value: party.id,
                                child: Text(party.name),
                              ),
                            )
                            .toList(),
                        onChanged: (id) {
                          if (id != null) {
                            setState(() => _partyId = id);
                          }
                        },
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _pickDate,
                          icon: const Icon(Icons.calendar_today_outlined),
                          label: Text(DateFormat.yMMMd().format(_date)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (var index = 0; index < _lines.length; index++)
                        _buildLine(index),
                      if (widget.products.isEmpty)
                        const Text('No products are available for this bill.'),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: widget.products.isEmpty
                              ? null
                              : () => setState(
                                  () => _lines.add(_EditableBillLine.empty()),
                                ),
                          icon: const Icon(Icons.add),
                          label: const Text('Add item'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          border: Border.all(color: colors.outlineVariant),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          children: [
                            _EditBillSummaryRow(
                              label: 'New total',
                              amount: _total,
                            ),
                            Divider(height: 20, color: colors.outlineVariant),
                            _EditBillSummaryRow(
                              label: 'Already paid',
                              amount: widget.bill.paidAmount,
                            ),
                          ],
                        ),
                      ),
                      if (_total < widget.bill.paidAmount)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'The new total cannot be less than the amount already paid.',
                            style: TextStyle(color: colors.error),
                          ),
                        ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            _error!,
                            style: TextStyle(color: colors.error),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: colors.outlineVariant),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _canSave ? _submit : null,
                      child: const Text('Save changes'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLine(int index) {
    final line = _lines[index];
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: line.productId,
                        decoration: const InputDecoration(labelText: 'Product'),
                        items: widget.products
                            .map(
                              (product) => DropdownMenuItem(
                                value: product.id,
                                child: Text(
                                  product.sku?.trim().isNotEmpty == true
                                      ? '${product.name} · ${product.sku}'
                                      : product.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (id) {
                          final product = widget.products
                              .where((item) => item.id == id)
                              .firstOrNull;
                          setState(() {
                            line.productId = id;
                            line.hsnController.text = product?.hsnCode ?? '';
                            line.gstController.text = (product?.gstRate ?? 18)
                                .toString();
                          });
                        },
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove item',
                      onPressed: _lines.length == 1
                          ? null
                          : () => setState(() {
                              _lines.removeAt(index).dispose();
                            }),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 1,
                      child: TextField(
                        controller: line.quantityController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          label: Text(
                            'Quantity',
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 1,
                      child: TextField(
                        controller: line.priceController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          label: Text(
                            'Unit price',
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: line.hsnController,
                        decoration: const InputDecoration(
                          label: Text(
                            'HSN/SAC',
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 1,
                      child: TextField(
                        controller: line.gstController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          label: Text(
                            'GST %',
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 1,
                      child: TextField(
                        controller: line.discountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          label: Text(
                            'Disc %',
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              formatCurrency(line.total),
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  double get _total {
    try {
      return BillTotals.calculate(
        _lines
            .map(
              (line) => BillLine(
                productId: line.productId ?? -1,
                quantity: line.quantity ?? 0,
                unitPrice: line.unitPrice ?? -1,
                gstRate: line.gstRate ?? -1,
                discPct: line.discountPercent ?? -1,
              ),
            )
            .toList(),
      ).grandTotal;
    } on ArgumentError {
      return 0;
    }
  }

  bool get _canSave {
    if (_numberController.text.trim().isEmpty ||
        _lines.isEmpty ||
        _total < widget.bill.paidAmount) {
      return false;
    }
    return _lines.every(
      (line) =>
          line.productId != null &&
          widget.products.any((product) => product.id == line.productId) &&
          line.quantity != null &&
          line.quantity!.isFinite &&
          line.quantity! > 0 &&
          line.unitPrice != null &&
          line.unitPrice!.isFinite &&
          line.unitPrice! >= 0 &&
          line.gstRate != null &&
          line.gstRate!.isFinite &&
          line.gstRate! >= 0 &&
          line.gstRate! <= 100 &&
          line.discountPercent != null &&
          line.discountPercent!.isFinite &&
          line.discountPercent! >= 0 &&
          line.discountPercent! <= 100,
    );
  }

  void _submit() {
    if (!_canSave) {
      setState(
        () => _error = 'Complete every item with a valid quantity and price.',
      );
      return;
    }
    Navigator.pop(
      context,
      _BillEditInput(
        number: _numberController.text.trim(),
        date: _date,
        partyId: _partyId,
        lines: _lines
            .map(
              (line) => BillLine(
                productId: line.productId!,
                quantity: line.quantity!,
                unitPrice: line.unitPrice!,
                hsnCode: line.hsnController.text.trim().isEmpty
                    ? null
                    : line.hsnController.text.trim(),
                gstRate: line.gstRate!,
                discPct: line.discountPercent!,
              ),
            )
            .toList(),
      ),
    );
  }

  Future<void> _pickDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (selected != null) {
      setState(() => _date = selected);
    }
  }
}

class _BillBadge extends StatelessWidget {
  const _BillBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'paid' => ('Paid', Colors.green),
      'partially_paid' => ('Partial', Colors.orange),
      _ => ('Unpaid', Theme.of(context).colorScheme.error),
    };
    return Chip(
      label: Text(label),
      visualDensity: VisualDensity.compact,
      backgroundColor: color.withValues(alpha: 0.12),
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.w600),
      side: BorderSide.none,
    );
  }
}

class _MoneyLabel extends StatelessWidget {
  const _MoneyLabel({required this.label, required this.amount});

  final String label;
  final double amount;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        Text(
          formatCurrency(amount),
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _EditBillSummaryRow extends StatelessWidget {
  const _EditBillSummaryRow({required this.label, required this.amount});

  final String label;
  final double amount;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        Text(
          formatCurrency(amount),
          textAlign: TextAlign.right,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _BillsError extends StatelessWidget {
  const _BillsError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Could not load bills.\n$error', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentInput {
  const _PaymentInput({
    required this.amount,
    required this.date,
    required this.mode,
  });

  final double amount;
  final DateTime date;
  final String mode;
}

class _BillEditInput {
  const _BillEditInput({
    required this.number,
    required this.date,
    required this.partyId,
    required this.lines,
  });

  final String number;
  final DateTime date;
  final int partyId;
  final List<BillLine> lines;
}

class _EditableBillLine {
  _EditableBillLine({
    required this.productId,
    required double quantity,
    required double unitPrice,
    String? hsnCode,
    double gstRate = 0,
    double discPct = 0,
  }) : quantityController = TextEditingController(
         text: _formatQuantity(quantity),
       ),
       priceController = TextEditingController(
         text: unitPrice.toStringAsFixed(2),
       ),
       hsnController = TextEditingController(text: hsnCode ?? ''),
       gstController = TextEditingController(text: gstRate.toString()),
       discountController = TextEditingController(text: discPct.toString());

  _EditableBillLine.empty()
    : productId = null,
      quantityController = TextEditingController(text: '1'),
      priceController = TextEditingController(text: '0.00'),
      hsnController = TextEditingController(),
      gstController = TextEditingController(text: '18'),
      discountController = TextEditingController(text: '0');

  int? productId;
  final TextEditingController quantityController;
  final TextEditingController priceController;
  final TextEditingController hsnController;
  final TextEditingController gstController;
  final TextEditingController discountController;

  double? get quantity => double.tryParse(quantityController.text.trim());
  double? get unitPrice => double.tryParse(priceController.text.trim());
  double? get gstRate => double.tryParse(gstController.text.trim());
  double? get discountPercent =>
      double.tryParse(discountController.text.trim());
  double get total {
    final count = quantity;
    final price = unitPrice;
    final discount = discountPercent;
    if (count == null ||
        price == null ||
        discount == null ||
        !count.isFinite ||
        !price.isFinite ||
        !discount.isFinite ||
        count <= 0 ||
        price < 0 ||
        discount < 0 ||
        discount > 100) {
      return 0;
    }
    return (count * price * (1 - discount / 100) * 100).roundToDouble() / 100;
  }

  void dispose() {
    quantityController.dispose();
    priceController.dispose();
    hsnController.dispose();
    gstController.dispose();
    discountController.dispose();
  }
}

String _formatQuantity(double quantity) {
  return quantity == quantity.roundToDouble()
      ? quantity.toInt().toString()
      : quantity.toString();
}
