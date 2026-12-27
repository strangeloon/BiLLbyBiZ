import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/core/formatting/formatters.dart';
import 'package:credit_ledger_app/features/bills/data/bill_invoice_service.dart';
import 'package:credit_ledger_app/features/bills/data/invoice_numbering.dart';
import 'package:credit_ledger_app/features/bills/presentation/bill_preview_screen.dart';
import 'package:credit_ledger_app/features/bills/providers/bill_providers.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:credit_ledger_app/features/products/providers/product_providers.dart';
import 'package:credit_ledger_app/features/settings/providers/business_settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class BillCreationScreen extends ConsumerStatefulWidget {
  const BillCreationScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<BillCreationScreen> createState() => _BillCreationScreenState();
}

class _BillCreationScreenState extends ConsumerState<BillCreationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _paidController = TextEditingController(text: '0');
  final _invoiceNumberController = TextEditingController();
  final _invoiceService = BillInvoiceService();
  final List<_BillLineEntry> _lines = [_BillLineEntry()];
  final _metadataControllers = {
    'delivery_note': TextEditingController(),
    'payment_terms': TextEditingController(),
    'supplier_ref': TextEditingController(),
    'other_ref': TextEditingController(),
    'buyer_order_no': TextEditingController(),
    'buyer_order_date': TextEditingController(),
    'despatch_doc_no': TextEditingController(),
    'delivery_note_date': TextEditingController(),
    'despatched_through': TextEditingController(),
    'destination': TextEditingController(),
    'terms_of_delivery': TextEditingController(),
  };
  BillType _type = BillType.order;
  late DateTime _billDate;
  int? _selectedPartyId;
  bool _saving = false;
  bool _loadingInvoiceNumber = true;
  bool _invoiceNumberManuallyEdited = false;
  int _invoiceNumberRequest = 0;

  @override
  void initState() {
    super.initState();
    _billDate = DateTime.now();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshGeneratedInvoiceNumber();
    });
  }

  @override
  void dispose() {
    _paidController.dispose();
    _invoiceNumberController.dispose();
    for (final controller in _metadataControllers.values) {
      controller.dispose();
    }
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parties = ref.watch(partiesProvider);
    final products = ref.watch(productsProvider);
    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(
              title: const Row(
                children: [
                  Icon(Icons.receipt_long_outlined),
                  SizedBox(width: 10),
                  Text('Create Bill'),
                ],
              ),
            ),
      body: parties.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _BillLoadError(
          message: 'Could not load parties.\n$error',
          onRetry: () {
            ref.invalidate(partiesProvider);
            ref.invalidate(productsProvider);
          },
        ),
        data: (allParties) => products.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => _BillLoadError(
            message: 'Could not load products.\n$error',
            onRetry: () => ref.invalidate(productsProvider),
          ),
          data: (allProducts) => _buildBillForm(allParties, allProducts),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          child: FilledButton.icon(
            onPressed: _saving || _loadingInvoiceNumber
                ? null
                : () {
                    final partyList = parties.asData?.value;
                    final productList = products.asData?.value;
                    if (partyList != null && productList != null) {
                      _saveBill(partyList, productList);
                    }
                  },
            icon: _saving || _loadingInvoiceNumber
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
            label: Text(
              _saving
                  ? 'Saving bill...'
                  : _loadingInvoiceNumber
                  ? 'Preparing invoice number...'
                  : 'Save & Preview PDF',
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBillForm(
    List<PartySummary> allParties,
    List<ProductRecord> products,
  ) {
    final availableParties = allParties
        .where(
          (party) => _type == BillType.order
              ? party.type != PartyType.supplier
              : party.type != PartyType.customer,
        )
        .toList();
    if (!availableParties.any((party) => party.id == _selectedPartyId)) {
      _selectedPartyId = null;
    }
    final previewLines = _readBillLines(products);
    final previewTotals = previewLines == null || previewLines.isEmpty
        ? null
        : BillTotals.calculate(previewLines);

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SegmentedButton<BillType>(
                    segments: const [
                      ButtonSegment(
                        value: BillType.order,
                        icon: Icon(Icons.shopping_bag_outlined),
                        label: Text('Order Bill'),
                      ),
                      ButtonSegment(
                        value: BillType.purchase,
                        icon: Icon(Icons.inventory_outlined),
                        label: Text('Purchase Bill'),
                      ),
                    ],
                    selected: {_type},
                    onSelectionChanged: (selection) {
                      _changeBillType(selection.first);
                    },
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _invoiceNumberController,
                          decoration: const InputDecoration(
                            labelText: 'Invoice No.',
                            prefixIcon: Icon(Icons.numbers_outlined),
                          ),
                          onChanged: (_) {
                            _invoiceNumberManuallyEdited = true;
                          },
                          validator: (value) => value?.trim().isNotEmpty == true
                              ? null
                              : 'Enter an invoice number.',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: OutlinedButton.icon(
                          onPressed: _pickBillDate,
                          icon: const Icon(Icons.calendar_today_outlined),
                          label: Text(
                            DateFormat('dd-MMM-yy').format(_billDate),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            softWrap: false,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Invoice references & delivery'),
                    children: [
                      _metadataField('delivery_note', 'Delivery Note'),
                      _metadataField('payment_terms', 'Mode/Terms of Payment'),
                      _metadataField('supplier_ref', "Supplier's Ref."),
                      _metadataField('other_ref', 'Other Ref.'),
                      _metadataField('buyer_order_no', 'Buyer Order No.'),
                      _metadataField(
                        'buyer_order_date',
                        'Buyer Order Date (DD-MMM-YY)',
                      ),
                      _metadataField(
                        'despatch_doc_no',
                        'Despatch Document No.',
                      ),
                      _metadataField(
                        'delivery_note_date',
                        'Delivery Note Date (DD-MMM-YY)',
                      ),
                      _metadataField(
                        'despatched_through',
                        'Despatched through',
                      ),
                      _metadataField('destination', 'Destination'),
                      _metadataField('terms_of_delivery', 'Terms of Delivery'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          isExpanded: true,
                          initialValue: _selectedPartyId,
                          decoration: InputDecoration(
                            labelText: _type == BillType.order
                                ? 'Customer'
                                : 'Supplier',
                            prefixIcon: const Icon(Icons.person_outline),
                          ),
                          items: availableParties
                              .map(
                                (party) => DropdownMenuItem(
                                  value: party.id,
                                  child: Text(
                                    party.phone?.trim().isNotEmpty == true
                                        ? '${party.name} · ${party.phone}'
                                        : party.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    softWrap: false,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _changeParty,
                          validator: (value) =>
                              value == null ? 'Select a party.' : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _addParty,
                        icon: const Icon(Icons.add),
                        label: const Text('New', maxLines: 1, softWrap: false),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Items',
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      TextButton.icon(
                        onPressed: _saving
                            ? null
                            : () =>
                                  setState(() => _lines.add(_BillLineEntry())),
                        icon: const Icon(Icons.add),
                        label: const Text('Add item'),
                      ),
                    ],
                  ),
                  if (products.isEmpty)
                    const _BillInfoCard(
                      message:
                          'Add products in the Products tab to create a bill.',
                    )
                  else
                    ..._lines.asMap().entries.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildLineCard(entry.key, entry.value, products),
                      ),
                    ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _paidController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Paid Now',
                      prefixIcon: Icon(Icons.payments_outlined),
                      helperText:
                          'Leave at 0 to record the full amount as due.',
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (value) {
                      final amount = double.tryParse(value?.trim() ?? '');
                      if (amount == null || !amount.isFinite || amount < 0) {
                        return 'Enter a valid nonnegative amount.';
                      }
                      if (_roundCurrency(amount) >
                          (previewTotals?.grandTotal ?? 0)) {
                        return 'Paid now cannot exceed the bill total.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  _BillTotalsCard(
                    totals: previewTotals,
                    paid: _readPaidAmount(),
                    due: (previewTotals?.grandTotal ?? 0) - _readPaidAmount(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'The invoice number, date, and tax details are saved with the bill.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLineCard(
    int index,
    _BillLineEntry line,
    List<ProductRecord> products,
  ) {
    final product = _productFor(line.productId, products);
    final lineTotal = _lineTotal(line);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: line.productId,
                    decoration: const InputDecoration(
                      labelText: 'Product',
                      prefixIcon: Icon(Icons.inventory_2_outlined),
                    ),
                    items: products
                        .map(
                          (item) => DropdownMenuItem(
                            value: item.id,
                            child: Text(
                              item.sku?.trim().isNotEmpty == true
                                  ? '${item.name} · ${item.sku}'
                                  : item.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (productId) =>
                        _changeProduct(line, productId, products),
                    validator: (value) =>
                        value == null ? 'Select a product.' : null,
                  ),
                ),
                if (_lines.length > 1)
                  IconButton(
                    onPressed: _saving
                        ? null
                        : () {
                            setState(() {
                              _lines.removeAt(index).dispose();
                            });
                          },
                    tooltip: 'Remove item',
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: line.quantityController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Quantity',
                      suffixText: product?.unit,
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (value) {
                      final quantity = double.tryParse(value?.trim() ?? '');
                      if (quantity == null ||
                          !quantity.isFinite ||
                          quantity <= 0) {
                        return 'Enter a quantity above 0.';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: line.priceController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Unit price',
                      prefixIcon: Icon(Icons.currency_rupee_rounded),
                    ),
                    onChanged: (_) {
                      line.priceOverridden = true;
                      setState(() {});
                    },
                    validator: (value) {
                      final price = double.tryParse(value?.trim() ?? '');
                      if (price == null || !price.isFinite || price < 0) {
                        return 'Enter a valid price.';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: line.hsnController,
                    decoration: const InputDecoration(labelText: 'HSN/SAC'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _lineNumberField(
                    controller: line.gstController,
                    label: 'GST %',
                    maximum: 100,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _lineNumberField(
                    controller: line.discountController,
                    label: 'Disc %',
                    maximum: 100,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  line.priceOverridden
                      ? 'Bill-only price override'
                      : 'Line total',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  formatCurrency(lineTotal),
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changeProduct(
    _BillLineEntry line,
    int? productId,
    List<ProductRecord> products,
  ) async {
    final selectedProduct = _productFor(productId, products);
    setState(() {
      line.productId = productId;
      line.priceOverridden = false;
      line.priceController.text = '';
      line.hsnController.text = selectedProduct?.hsnCode ?? '';
      line.gstController.text = (selectedProduct?.gstRate ?? 18).toString();
      line.discountController.text = '0';
    });
    if (selectedProduct == null) {
      return;
    }
    await _updateLinePrice(line, selectedProduct);
  }

  Future<void> _changeParty(int? partyId) async {
    setState(() => _selectedPartyId = partyId);
    final products = ref.read(productsProvider).asData?.value ?? [];
    final selectedLines = _lines
        .where((line) => line.productId != null && !line.priceOverridden)
        .toList();
    for (final line in selectedLines) {
      final product = _productFor(line.productId, products);
      if (product != null) {
        await _updateLinePrice(line, product);
      }
    }
  }

  Future<void> _updateLinePrice(
    _BillLineEntry line,
    ProductRecord product,
  ) async {
    try {
      final partyId = _selectedPartyId;
      final price = partyId == null
          ? product.defaultPrice
          : await (await ref.read(ledgerRepositoryProvider.future))
                .productPriceForParty(partyId: partyId, productId: product.id);
      if (!mounted || line.productId != product.id || line.priceOverridden) {
        return;
      }
      setState(() {
        line.priceController.text = price.toStringAsFixed(2);
      });
    } catch (error) {
      _showMessage('Could not load the price for ${product.name}: $error');
    }
  }

  void _changeBillType(BillType type) {
    setState(() {
      _type = type;
      final party = _selectedPartyId == null
          ? null
          : ref
                .read(partiesProvider)
                .asData
                ?.value
                .where((item) => item.id == _selectedPartyId)
                .firstOrNull;
      if (party != null &&
          (type == BillType.order
              ? party.type == PartyType.supplier
              : party.type == PartyType.customer)) {
        _selectedPartyId = null;
      }
    });
    _changeParty(_selectedPartyId);
  }

  Widget _metadataField(String key, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextFormField(
      controller: _metadataControllers[key],
      decoration: InputDecoration(labelText: label),
    ),
  );

  Widget _lineNumberField({
    required TextEditingController controller,
    required String label,
    required double maximum,
  }) => TextFormField(
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => setState(() {}),
    validator: (value) {
      final number = double.tryParse(value?.trim() ?? '');
      if (number == null || !number.isFinite || number < 0) {
        return 'Enter a valid rate.';
      }
      if (number > maximum) return 'Max $maximum%.';
      return null;
    },
  );

  Future<void> _pickBillDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _billDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _billDate = picked);
      _refreshGeneratedInvoiceNumber(picked);
    }
  }

  Future<void> _refreshGeneratedInvoiceNumber([DateTime? billDate]) async {
    final date = billDate ?? _billDate;
    final request = ++_invoiceNumberRequest;
    if (!_invoiceNumberManuallyEdited && mounted) {
      setState(() => _loadingInvoiceNumber = true);
    }
    try {
      final bills = await ref.read(billsProvider.future);
      if (!mounted ||
          request != _invoiceNumberRequest ||
          _invoiceNumberManuallyEdited ||
          _billDate != date) {
        return;
      }
      setState(() {
        _invoiceNumberController.text = generateNextInvoiceNumber(
          date,
          bills.map((bill) => bill.billNumber),
        );
      });
    } catch (error) {
      if (mounted && request == _invoiceNumberRequest) {
        _showMessage('Could not generate an invoice number: $error');
      }
    } finally {
      if (mounted && request == _invoiceNumberRequest) {
        setState(() => _loadingInvoiceNumber = false);
      }
    }
  }

  Future<void> _addParty() async {
    final draft = await showModalBottomSheet<_QuickPartyDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _QuickPartyForm(type: _type),
    );
    if (draft == null || !mounted) {
      return;
    }
    try {
      final repository = await ref.read(ledgerRepositoryProvider.future);
      final id = await repository.createParty(
        name: draft.name,
        phone: draft.phone,
        addressLine1: draft.addressLine1,
        addressLine2: draft.addressLine2,
        stateName: draft.stateName,
        stateCode: draft.stateCode,
        gstin: draft.gstin,
        udyamNo: draft.udyamNo,
        type: draft.type,
        openingBalance: draft.openingBalance,
      );
      ref.invalidate(partiesProvider);
      await ref.read(partiesProvider.future);
      if (!mounted) {
        return;
      }
      setState(() => _selectedPartyId = id);
      await _changeParty(id);
    } catch (error) {
      _showMessage('Could not create the party: $error');
    }
  }

  Future<void> _saveBill(
    List<PartySummary> parties,
    List<ProductRecord> products,
  ) async {
    if (_saving ||
        _loadingInvoiceNumber ||
        !_formKey.currentState!.validate()) {
      return;
    }
    final partyId = _selectedPartyId;
    if (partyId == null) {
      _showMessage('Select a party before saving.');
      return;
    }
    final party = parties.where((item) => item.id == partyId).firstOrNull;
    if (party == null) {
      _showMessage('The selected party is no longer available.');
      return;
    }
    final lines = _readBillLines(products);
    if (lines == null || lines.isEmpty) {
      _showMessage('Complete every product line with valid values.');
      return;
    }
    final totals = BillTotals.calculate(lines);
    final invoiceLines = <BillInvoiceLine>[];
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final product = _productFor(line.productId, products)!;
      final amounts = totals.lines[index];
      invoiceLines.add(
        BillInvoiceLine(
          name: product.name,
          sku: product.sku,
          hsnCode: line.hsnCode,
          unit: product.unit,
          quantity: line.quantity,
          unitPrice: line.unitPrice,
          lineTotal: amounts.taxableValue,
          gstRate: line.gstRate,
          discountPercent: line.discPct,
        ),
      );
    }

    final totalAmount = totals.grandTotal;
    final paidAmount = _roundCurrency(_readPaidAmount());
    if (paidAmount > totalAmount) {
      _showMessage('Paid now cannot exceed the bill total.');
      return;
    }
    final billDate = _billDate;
    final billNumber = _invoiceNumberController.text.trim();
    String? readMetadata(String key) =>
        _optionalText(_metadataControllers[key]!.text);
    final buyerOrderDate = _parseOptionalDate(readMetadata('buyer_order_date'));
    final deliveryNoteDate = _parseOptionalDate(
      readMetadata('delivery_note_date'),
    );
    if (buyerOrderDate == _invalidDate || deliveryNoteDate == _invalidDate) {
      _showMessage('Enter reference dates as DD-MMM-YY or YYYY-MM-DD.');
      return;
    }
    setState(() => _saving = true);
    late final BusinessSettings settings;
    try {
      settings = await ref.read(businessSettingsProvider.future);
    } catch (error) {
      _showMessage('Could not load seller settings: $error');
      if (mounted) {
        setState(() => _saving = false);
      }
      return;
    }
    final invoice = BillInvoiceData(
      billNumber: billNumber,
      billType: _type.name,
      billDate: billDate,
      partyName: party.name,
      partyPhone: party.phone,
      partyAddressLine1: party.addressLine1,
      partyAddressLine2: party.addressLine2,
      partyStateName: party.stateName,
      partyStateCode: party.stateCode,
      partyGstin: party.gstin,
      partyUdyamNo: party.udyamNo,
      seller: BillInvoiceSeller(
        name: settings.name,
        addressLine1: settings.addressLine1,
        addressLine2: settings.addressLine2,
        stateName: settings.stateName,
        stateCode: settings.stateCode,
        gstin: settings.gstin,
        udyamNo: settings.udyamNo,
      ),
      lines: invoiceLines,
      totalAmount: totalAmount,
      paidAmount: paidAmount,
      deliveryNote: readMetadata('delivery_note'),
      paymentTerms: readMetadata('payment_terms'),
      supplierRef: readMetadata('supplier_ref'),
      otherRef: readMetadata('other_ref'),
      buyerOrderNo: readMetadata('buyer_order_no'),
      buyerOrderDate: readMetadata('buyer_order_date'),
      despatchDocNo: readMetadata('despatch_doc_no'),
      deliveryNoteDate: readMetadata('delivery_note_date'),
      despatchedThrough: readMetadata('despatched_through'),
      destination: readMetadata('destination'),
      termsOfDelivery: readMetadata('terms_of_delivery'),
      subtotal: totals.subtotal,
      cgstAmount: totals.cgstAmount,
      sgstAmount: totals.sgstAmount,
      roundOff: totals.roundOff,
      totalQuantity: totals.totalQuantity,
    );

    SavedInvoiceFile? savedFile;
    var billWasSaved = false;
    var hasNegativeStock = false;
    try {
      final repository = await ref.read(ledgerRepositoryProvider.future);
      if (await repository.billNumberInUse(billNumber)) {
        throw StateError('Invoice number "$billNumber" is already in use.');
      }
      savedFile = await _invoiceService.createAndSave(invoice);
      final savedBill = await repository.saveBill(
        BillDraft(
          billNumber: billNumber,
          type: _type,
          partyId: party.id,
          billDate: billDate,
          lines: lines,
          paidAmount: paidAmount,
          pdfPath: savedFile.path,
          deliveryNote: readMetadata('delivery_note'),
          paymentTerms: readMetadata('payment_terms'),
          supplierRef: readMetadata('supplier_ref'),
          otherRef: readMetadata('other_ref'),
          buyerOrderNo: readMetadata('buyer_order_no'),
          buyerOrderDate: _dateForStorage(buyerOrderDate),
          despatchDocNo: readMetadata('despatch_doc_no'),
          deliveryNoteDate: _dateForStorage(deliveryNoteDate),
          despatchedThrough: readMetadata('despatched_through'),
          destination: readMetadata('destination'),
          termsOfDelivery: readMetadata('terms_of_delivery'),
        ),
      );
      billWasSaved = true;
      hasNegativeStock = savedBill.hasNegativeStock;
      ref.invalidate(partiesProvider);
      ref.invalidate(productsProvider);
      ref.invalidate(billsProvider);
      ref.invalidate(partyLedgerProvider(party.id));
      if (!mounted) {
        return;
      }
      _resetDraft();
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => BillPreviewScreen(
            invoice: invoice,
            pdfBytes: savedFile!.bytes,
            filePath: savedFile.path,
          ),
        ),
      );
      if (hasNegativeStock && mounted) {
        _showMessage(
          'Bill saved. Warning: one or more products are now below zero stock.',
        );
      }
    } catch (error) {
      var message = billWasSaved
          ? 'Bill saved, but could not open the preview: $error'
          : 'Could not save the bill: $error';
      if (!billWasSaved && savedFile != null) {
        try {
          await _invoiceService.delete(savedFile.path);
        } catch (cleanupError) {
          message += '\nThe generated PDF could not be removed: $cleanupError';
        }
      }
      _showMessage(message);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _resetDraft() {
    _formKey.currentState?.reset();
    for (final line in _lines) {
      line.dispose();
    }
    _lines
      ..clear()
      ..add(_BillLineEntry());
    final billDate = DateTime.now();
    setState(() {
      _type = BillType.order;
      _billDate = billDate;
      _selectedPartyId = null;
      _paidController.text = '0';
      _invoiceNumberController.clear();
      _invoiceNumberManuallyEdited = false;
      _loadingInvoiceNumber = true;
      for (final controller in _metadataControllers.values) {
        controller.clear();
      }
    });
    _refreshGeneratedInvoiceNumber(billDate);
  }

  double _lineTotal(_BillLineEntry line) {
    final quantity = double.tryParse(line.quantityController.text.trim());
    final price = double.tryParse(line.priceController.text.trim());
    final discount = double.tryParse(line.discountController.text.trim()) ?? 0;
    if (quantity == null ||
        price == null ||
        !quantity.isFinite ||
        !price.isFinite ||
        quantity <= 0 ||
        price < 0 ||
        discount < 0 ||
        discount > 100) {
      return 0;
    }
    return _roundCurrency(quantity * price * (1 - discount / 100));
  }

  List<BillLine>? _readBillLines(List<ProductRecord> products) {
    final lines = <BillLine>[];
    for (final entry in _lines) {
      final product = _productFor(entry.productId, products);
      final quantity = double.tryParse(entry.quantityController.text.trim());
      final unitPrice = double.tryParse(entry.priceController.text.trim());
      final gstRate = double.tryParse(entry.gstController.text.trim());
      final discount = double.tryParse(entry.discountController.text.trim());
      if (product == null ||
          quantity == null ||
          unitPrice == null ||
          gstRate == null ||
          discount == null ||
          !quantity.isFinite ||
          !unitPrice.isFinite ||
          !gstRate.isFinite ||
          !discount.isFinite ||
          quantity <= 0 ||
          unitPrice < 0 ||
          gstRate < 0 ||
          gstRate > 100 ||
          discount < 0 ||
          discount > 100) {
        return null;
      }
      lines.add(
        BillLine(
          productId: product.id,
          quantity: quantity,
          unitPrice: unitPrice,
          hsnCode: _optionalText(entry.hsnController.text),
          gstRate: gstRate,
          discPct: discount,
        ),
      );
    }
    return lines;
  }

  double _readPaidAmount() {
    final paid = double.tryParse(_paidController.text.trim());
    return paid != null && paid.isFinite && paid >= 0
        ? _roundCurrency(paid)
        : 0;
  }

  static ProductRecord? _productFor(
    int? productId,
    List<ProductRecord> products,
  ) {
    if (productId == null) {
      return null;
    }
    return products.where((item) => item.id == productId).firstOrNull;
  }

  static double _roundCurrency(double value) =>
      (value * 100).roundToDouble() / 100;

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _BillLineEntry {
  int? productId;
  bool priceOverridden = false;
  final quantityController = TextEditingController(text: '1');
  final priceController = TextEditingController();
  final hsnController = TextEditingController();
  final gstController = TextEditingController(text: '18');
  final discountController = TextEditingController(text: '0');

  void dispose() {
    quantityController.dispose();
    priceController.dispose();
    hsnController.dispose();
    gstController.dispose();
    discountController.dispose();
  }
}

class _BillLoadError extends StatelessWidget {
  const _BillLoadError({required this.message, required this.onRetry});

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
            Text(message, textAlign: TextAlign.center),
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

class _BillInfoCard extends StatelessWidget {
  const _BillInfoCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: Padding(padding: const EdgeInsets.all(16), child: Text(message)),
    );
  }
}

class _BillTotalsCard extends StatelessWidget {
  const _BillTotalsCard({
    required this.totals,
    required this.paid,
    required this.due,
  });

  final BillTotals? totals;
  final double paid;
  final double due;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _totalRow(context, 'Taxable subtotal', totals?.subtotal ?? 0),
            const SizedBox(height: 6),
            _totalRow(context, 'CGST', totals?.cgstAmount ?? 0),
            const SizedBox(height: 6),
            _totalRow(context, 'SGST', totals?.sgstAmount ?? 0),
            const SizedBox(height: 6),
            _totalRow(context, 'Round Off', totals?.roundOff ?? 0),
            const Divider(height: 20),
            _totalRow(context, 'Grand total', totals?.grandTotal ?? 0),
            const SizedBox(height: 8),
            _totalRow(context, 'Paid now', paid),
            const Divider(height: 20),
            _totalRow(context, 'Balance due', due, bold: true),
          ],
        ),
      ),
    );
  }

  Widget _totalRow(
    BuildContext context,
    String label,
    double amount, {
    bool bold = false,
  }) {
    final style = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(fontWeight: bold ? FontWeight.w700 : FontWeight.w500);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(formatCurrency(amount), style: style),
      ],
    );
  }
}

class _QuickPartyDraft {
  const _QuickPartyDraft({
    required this.name,
    required this.type,
    required this.openingBalance,
    this.phone,
    this.addressLine1,
    this.addressLine2,
    this.stateName,
    this.stateCode,
    this.gstin,
    this.udyamNo,
  });

  final String name;
  final PartyType type;
  final double openingBalance;
  final String? phone;
  final String? addressLine1;
  final String? addressLine2;
  final String? stateName;
  final String? stateCode;
  final String? gstin;
  final String? udyamNo;
}

class _QuickPartyForm extends StatefulWidget {
  const _QuickPartyForm({required this.type});

  final BillType type;

  @override
  State<_QuickPartyForm> createState() => _QuickPartyFormState();
}

class _QuickPartyFormState extends State<_QuickPartyForm> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _address1Controller = TextEditingController();
  final _address2Controller = TextEditingController();
  final _stateController = TextEditingController();
  final _stateCodeController = TextEditingController();
  final _gstinController = TextEditingController();
  final _udyamController = TextEditingController();
  final _openingController = TextEditingController(text: '0');
  late PartyType _partyType = _defaultPartyType;

  PartyType get _defaultPartyType =>
      widget.type == BillType.order ? PartyType.customer : PartyType.supplier;

  List<PartyType> get _availableTypes => widget.type == BillType.order
      ? const [PartyType.customer, PartyType.both]
      : const [PartyType.supplier, PartyType.both];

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
    _openingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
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
              Text(
                'Add ${widget.type == BillType.order ? 'Customer' : 'Supplier'}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameController,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: (value) =>
                    value?.trim().isNotEmpty == true ? null : 'Enter a name.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone (optional)',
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
                initialValue: _partyType,
                decoration: const InputDecoration(labelText: 'Party type'),
                items: _availableTypes
                    .map(
                      (type) => DropdownMenuItem(
                        value: type,
                        child: Text(_partyTypeLabel(type)),
                      ),
                    )
                    .toList(),
                onChanged: (type) {
                  if (type != null) {
                    setState(() => _partyType = type);
                  }
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _openingController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Opening balance',
                  helperText: 'Positive: they owe you. Negative: you owe them.',
                ),
                validator: (value) {
                  final amount = double.tryParse(value?.trim() ?? '');
                  if (amount == null || !amount.isFinite) {
                    return 'Enter a valid amount.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _save,
                  child: const Text('Add party'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _save() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final openingBalance = double.parse(_openingController.text.trim());
    Navigator.of(context).pop(
      _QuickPartyDraft(
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        type: _partyType,
        openingBalance: openingBalance,
        addressLine1: _optionalText(_address1Controller.text),
        addressLine2: _optionalText(_address2Controller.text),
        stateName: _optionalText(_stateController.text),
        stateCode: _optionalText(_stateCodeController.text),
        gstin: _optionalText(_gstinController.text),
        udyamNo: _optionalText(_udyamController.text),
      ),
    );
  }

  static String _partyTypeLabel(PartyType type) => switch (type) {
    PartyType.customer => 'Customer',
    PartyType.supplier => 'Supplier',
    PartyType.both => 'Customer & Supplier',
  };
}

String? _optionalText(String value) =>
    value.trim().isEmpty ? null : value.trim();

final DateTime _invalidDate = DateTime(0);

DateTime? _parseOptionalDate(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  final text = value.trim();
  final isoDate = DateTime.tryParse(text);
  if (isoDate != null) return isoDate;
  try {
    return DateFormat('dd-MMM-yy', 'en').parseStrict(text);
  } on FormatException {
    return _invalidDate;
  }
}

String? _dateForStorage(DateTime? date) =>
    date == null ? null : DateFormat('yyyy-MM-dd').format(date);
