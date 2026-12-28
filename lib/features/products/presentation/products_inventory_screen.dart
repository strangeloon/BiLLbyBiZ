import 'package:credit_ledger_app/core/database/ledger_repository.dart';
import 'package:credit_ledger_app/core/formatting/formatters.dart';
import 'package:credit_ledger_app/features/parties/providers/party_providers.dart';
import 'package:credit_ledger_app/features/products/providers/product_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

Future<bool> _confirmAndDeleteProduct(
  BuildContext context,
  WidgetRef ref,
  ProductRecord product,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Delete ${product.name}?'),
      content: const Text(
        'This permanently deletes the product and its customer-specific prices.',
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
    final result = await repository.deleteProduct(product.id);
    if (!context.mounted) return false;
    if (!result.deleted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cannot delete ${product.name}; active bill(s) '
            '${result.activeBillNumbers.join(', ')} reference it.',
          ),
        ),
      );
      return false;
    }
    ref.invalidate(productsProvider);
    ref.invalidate(productCustomerPricesProvider(product.id));
    return true;
  } catch (error) {
    if (!context.mounted) return false;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Could not delete product: $error')));
    return false;
  }
}

class ProductsInventoryScreen extends ConsumerWidget {
  const ProductsInventoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(productsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.inventory_2_outlined),
            SizedBox(width: 10),
            Text('Products & Inventory'),
          ],
        ),
      ),
      body: products.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _InventoryError(
          message: 'Could not load products.\n$error',
          onRetry: () => ref.invalidate(productsProvider),
        ),
        data: (items) {
          final lowStockCount = items.where((item) => item.isLowStock).length;
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(productsProvider);
              await ref.read(productsProvider.future);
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
                            'Inventory',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${items.length} products · $lowStockCount low on stock',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () => _showProductForm(context, ref),
                              icon: const Icon(Icons.add),
                              label: const Text('Add Product'),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(50),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (items.isEmpty)
                            const _EmptyInventory()
                          else
                            ...items.map(
                              (product) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _ProductCard(
                                  product: product,
                                  onTap: () =>
                                      _showProductDetail(context, ref, product),
                                  onDelete: () => _confirmAndDeleteProduct(
                                    context,
                                    ref,
                                    product,
                                  ),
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

  Future<void> _showProductForm(
    BuildContext context,
    WidgetRef ref, {
    ProductRecord? product,
  }) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _ProductFormSheet(product: product),
    );
    if (saved == true) {
      ref.invalidate(productsProvider);
    }
  }

  Future<void> _showProductDetail(
    BuildContext context,
    WidgetRef ref,
    ProductRecord product,
  ) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _ProductDetailSheet(product: product),
    );
    if (changed == true) {
      ref.invalidate(productsProvider);
      ref.invalidate(productCustomerPricesProvider(product.id));
    }
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.onTap,
    required this.onDelete,
  });

  final ProductRecord product;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final lowStock = product.isLowStock;
    final highlight = lowStock ? const Color(0xFFB42318) : null;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: lowStock ? const Color(0xFFFFF5F3) : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: lowStock
              ? const Color(0xFFF2C7C2)
              : Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 21,
                    backgroundColor: lowStock
                        ? const Color(0xFFFDE7E4)
                        : Theme.of(context).colorScheme.primaryContainer,
                    foregroundColor:
                        highlight ?? Theme.of(context).colorScheme.primary,
                    child: Icon(
                      lowStock
                          ? Icons.warning_amber_rounded
                          : Icons.inventory_2_outlined,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          product.sku?.trim().isNotEmpty == true
                              ? 'SKU: ${product.sku}'
                              : 'No SKU',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                  if (lowStock)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDE7E4),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: const Text(
                        'LOW STOCK',
                        style: TextStyle(
                          color: Color(0xFFB42318),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .3,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _ProductValue(
                      label: 'Current Stock',
                      value: _formatQuantity(product.stockQuantity),
                      color: highlight,
                    ),
                  ),
                  Expanded(
                    child: _ProductValue(label: 'Unit', value: product.unit),
                  ),
                  Expanded(
                    child: _ProductValue(
                      label: 'Default Price',
                      value: formatCurrency(product.defaultPrice),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    'Reorder at ${_formatQuantity(product.reorderLevel)} ${product.unit}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: onDelete,
                    tooltip: 'Delete ${product.name}',
                    icon: const Icon(Icons.delete_outline),
                    color: Theme.of(context).colorScheme.error,
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductValue extends StatelessWidget {
  const _ProductValue({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: color ?? Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptyInventory extends StatelessWidget {
  const _EmptyInventory();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52, horizontal: 24),
      child: Column(
        children: [
          Icon(
            Icons.inventory_2_outlined,
            size: 44,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'No products yet',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text('Add a product to start tracking your inventory.'),
        ],
      ),
    );
  }
}

class _InventoryError extends StatelessWidget {
  const _InventoryError({required this.message, required this.onRetry});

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

class _ProductFormSheet extends ConsumerStatefulWidget {
  const _ProductFormSheet({this.product});

  final ProductRecord? product;

  @override
  ConsumerState<_ProductFormSheet> createState() => _ProductFormSheetState();
}

class _ProductFormSheetState extends ConsumerState<_ProductFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _skuController;
  late final TextEditingController _unitController;
  late final TextEditingController _stockController;
  late final TextEditingController _reorderController;
  late final TextEditingController _priceController;
  late final TextEditingController _hsnController;
  late final TextEditingController _gstController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _nameController = TextEditingController(text: product?.name ?? '');
    _skuController = TextEditingController(text: product?.sku ?? '');
    _unitController = TextEditingController(text: product?.unit ?? '');
    _stockController = TextEditingController(
      text: product == null ? '0' : _formatQuantity(product.stockQuantity),
    );
    _reorderController = TextEditingController(
      text: product == null ? '0' : _formatQuantity(product.reorderLevel),
    );
    _priceController = TextEditingController(
      text: product == null ? '' : _formatQuantity(product.defaultPrice),
    );
    _hsnController = TextEditingController(text: product?.hsnCode ?? '');
    _gstController = TextEditingController(
      text: product == null ? '18' : _formatQuantity(product.gstRate),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _skuController.dispose();
    _unitController.dispose();
    _stockController.dispose();
    _reorderController.dispose();
    _priceController.dispose();
    _hsnController.dispose();
    _gstController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.product != null;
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
                      editing ? 'Edit Product' : 'Add Product',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (widget.product case final product?)
                    IconButton(
                      onPressed: _saving ? null : () => _deleteProduct(product),
                      tooltip: 'Delete ${product.name}',
                      icon: const Icon(Icons.delete_outline),
                      color: Theme.of(context).colorScheme.error,
                    ),
                ],
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Product name',
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a product name.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _skuController,
                decoration: const InputDecoration(
                  labelText: 'SKU (optional)',
                  prefixIcon: Icon(Icons.qr_code_2_rounded),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _unitController,
                decoration: const InputDecoration(
                  labelText: 'Unit (e.g. pcs, kg, box)',
                  prefixIcon: Icon(Icons.straighten_rounded),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a unit.'
                    : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _numberField(
                      controller: _stockController,
                      label: 'Current stock',
                      allowNegative: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _numberField(
                      controller: _reorderController,
                      label: 'Reorder level',
                      nonnegative: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _numberField(
                controller: _priceController,
                label: 'Default price',
                nonnegative: true,
                prefixIcon: Icons.currency_rupee_rounded,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _hsnController,
                      decoration: const InputDecoration(
                        labelText: 'HSN/SAC code',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _numberField(
                      controller: _gstController,
                      label: 'GST rate (%)',
                      nonnegative: true,
                      maximum: 100,
                    ),
                  ),
                ],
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
                      : Icon(editing ? Icons.save_outlined : Icons.add),
                  label: Text(_saving ? 'Saving…' : 'Save product'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _numberField({
    required TextEditingController controller,
    required String label,
    bool nonnegative = false,
    bool allowNegative = false,
    double? maximum,
    IconData? prefixIcon,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.numberWithOptions(
        decimal: true,
        signed: allowNegative,
      ),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
      ),
      validator: (value) {
        final number = double.tryParse(value?.trim() ?? '');
        if (number == null || !number.isFinite) {
          return 'Enter a valid number.';
        }
        if (nonnegative && number < 0) return 'Must be zero or more.';
        if (maximum != null && number > maximum) {
          return 'Must be $maximum or less.';
        }
        return null;
      },
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final repository = await ref.read(ledgerRepositoryProvider.future);
      final name = _nameController.text.trim();
      final sku = _skuController.text.trim();
      final unit = _unitController.text.trim();
      final stockQuantity = double.parse(_stockController.text.trim());
      final reorderLevel = double.parse(_reorderController.text.trim());
      final defaultPrice = double.parse(_priceController.text.trim());
      final hsnCode = _hsnController.text.trim();
      final gstRate = double.parse(_gstController.text.trim());
      final product = widget.product;
      if (product == null) {
        await repository.createProduct(
          name: name,
          sku: sku.isEmpty ? null : sku,
          unit: unit,
          stockQuantity: stockQuantity,
          reorderLevel: reorderLevel,
          defaultPrice: defaultPrice,
          hsnCode: hsnCode.isEmpty ? null : hsnCode,
          gstRate: gstRate,
        );
      } else {
        await repository.updateProduct(
          id: product.id,
          name: name,
          sku: sku.isEmpty ? null : sku,
          unit: unit,
          stockQuantity: stockQuantity,
          reorderLevel: reorderLevel,
          defaultPrice: defaultPrice,
          hsnCode: hsnCode.isEmpty ? null : hsnCode,
          gstRate: gstRate,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save product: $error')));
    }
  }

  Future<void> _deleteProduct(ProductRecord product) async {
    final deleted = await _confirmAndDeleteProduct(context, ref, product);
    if (deleted && mounted) Navigator.of(context).pop(true);
  }
}

class _ProductDetailSheet extends ConsumerStatefulWidget {
  const _ProductDetailSheet({required this.product});

  final ProductRecord product;

  @override
  ConsumerState<_ProductDetailSheet> createState() =>
      _ProductDetailSheetState();
}

class _ProductDetailSheetState extends ConsumerState<_ProductDetailSheet> {
  final _priceFormKey = GlobalKey<FormState>();
  final _priceController = TextEditingController();
  int? _selectedCustomerId;
  bool _savingPrice = false;

  @override
  void initState() {
    super.initState();
    ref.invalidate(productCustomersProvider);
  }

  @override
  void dispose() {
    _priceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final customers = ref.watch(productCustomersProvider);
    final customPrices = ref.watch(productCustomerPricesProvider(product.id));
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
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
                    product.name,
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'Edit product',
                  onPressed: _editProduct,
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: 'Delete ${product.name}',
                  onPressed: _deleteProduct,
                  icon: const Icon(Icons.delete_outline),
                  color: Theme.of(context).colorScheme.error,
                ),
              ],
            ),
            if (product.sku?.isNotEmpty == true)
              Text(
                'SKU: ${product.sku}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _InfoPill(
                  label: 'Stock',
                  value:
                      '${_formatQuantity(product.stockQuantity)} ${product.unit}',
                  low: product.isLowStock,
                ),
                _InfoPill(
                  label: 'Reorder at',
                  value:
                      '${_formatQuantity(product.reorderLevel)} ${product.unit}',
                ),
                _InfoPill(
                  label: 'Default',
                  value: formatCurrency(product.defaultPrice),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              'Customer-Specific Prices',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Custom prices override the default for the selected customer.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            customPrices.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, stackTrace) => _InlineError(
                message: 'Could not load customer prices: $error',
                onRetry: () =>
                    ref.invalidate(productCustomerPricesProvider(product.id)),
              ),
              data: (prices) => Column(
                children: prices
                    .map(
                      (price) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(price.partyName),
                        subtitle: const Text('Custom price'),
                        trailing: Text(
                          formatCurrency(price.customPrice),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        onTap: () => _selectPrice(price),
                      ),
                    )
                    .toList(),
              ),
            ),
            customers.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (error, stackTrace) => _InlineError(
                message: 'Could not load customers: $error',
                onRetry: () => ref.invalidate(productCustomersProvider),
              ),
              data: (options) {
                if (options.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Add a customer or customer & supplier party to set a '
                      'custom price.',
                    ),
                  );
                }
                final loadedPrices =
                    customPrices.asData?.value ?? const <CustomerPriceRecord>[];
                return Form(
                  key: _priceFormKey,
                  child: Column(
                    children: [
                      DropdownButtonFormField<int>(
                        initialValue: _selectedCustomerId,
                        decoration: const InputDecoration(
                          labelText: 'Customer',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        items: options
                            .map(
                              (customer) => DropdownMenuItem<int>(
                                key: ValueKey(customer.id),
                                value: customer.id,
                                child: Text(customer.name),
                              ),
                            )
                            .toList(),
                        onChanged: (customerId) {
                          CustomerPriceRecord? matching;
                          for (final price in loadedPrices) {
                            if (price.partyId == customerId) {
                              matching = price;
                              break;
                            }
                          }
                          setState(() {
                            _selectedCustomerId = customerId;
                            _priceController.text =
                                matching?.customPrice.toString() ?? '';
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _priceController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Custom price',
                          prefixIcon: Icon(Icons.currency_rupee_rounded),
                        ),
                        validator: (value) {
                          final price = double.tryParse(value?.trim() ?? '');
                          if (price == null || !price.isFinite || price < 0) {
                            return 'Enter a valid nonnegative price.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _savingPrice || _selectedCustomerId == null
                              ? null
                              : () => _savePrice(loadedPrices),
                          icon: _savingPrice
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.price_change_outlined),
                          label: const Text('Save customer price'),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _selectPrice(CustomerPriceRecord price) {
    setState(() {
      _selectedCustomerId = price.partyId;
      _priceController.text = price.customPrice.toString();
    });
  }

  Future<void> _savePrice(List<CustomerPriceRecord> prices) async {
    if (!_priceFormKey.currentState!.validate()) return;
    setState(() => _savingPrice = true);
    try {
      final repository = await ref.read(ledgerRepositoryProvider.future);
      await repository.setCustomerPrice(
        partyId: _selectedCustomerId!,
        productId: widget.product.id,
        customPrice: double.parse(_priceController.text.trim()),
      );
      ref.invalidate(productCustomerPricesProvider(widget.product.id));
      if (mounted) {
        setState(() => _savingPrice = false);
        final isOverride = prices.any(
          (price) => price.partyId == _selectedCustomerId,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isOverride ? 'Customer price updated.' : 'Customer price saved.',
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _savingPrice = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save customer price: $error')),
      );
    }
  }

  Future<void> _editProduct() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _ProductFormSheet(product: widget.product),
    );
    if (saved == true && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _deleteProduct() async {
    final deleted = await _confirmAndDeleteProduct(
      context,
      ref,
      widget.product,
    );
    if (deleted && mounted) Navigator.of(context).pop(true);
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.label, required this.value, this.low = false});

  final String label;
  final String value;
  final bool low;

  @override
  Widget build(BuildContext context) {
    final color = low
        ? const Color(0xFFB42318)
        : Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: color, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.error_outline, color: Color(0xFFB42318)),
      title: Text(message),
      trailing: IconButton(
        tooltip: 'Retry',
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
      ),
    );
  }
}

String _formatQuantity(double quantity) {
  return quantity == quantity.roundToDouble()
      ? quantity.toStringAsFixed(0)
      : quantity.toString();
}
