import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../models/material.dart';
import '../../services/app_data.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/form_helpers.dart';
import '../../widgets/page_container.dart';
import '../../widgets/receipt_image.dart';
import '../../widgets/tmds_header.dart';

class AddMaterialScreen extends StatefulWidget {
  const AddMaterialScreen({super.key, this.material});

  final MaterialItem? material;

  @override
  State<AddMaterialScreen> createState() => _AddMaterialScreenState();
}

class _AddMaterialScreenState extends State<AddMaterialScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameFocus = FocusNode();
  final _supplierFocus = FocusNode();
  final _priceFocus = FocusNode();
  late final TextEditingController _receiptNameCtrl;
  late final TextEditingController _overallPriceCtrl;
  late final TextEditingController _supplierCtrl;

  String? receiptPath;
  Uint8List? _pendingReceiptBytes;
  String? _photoError;
  String? _productsError;
  bool _isSaving = false;
  List<MaterialProduct> _products = [];

  @override
  void initState() {
    super.initState();
    _receiptNameCtrl = TextEditingController(text: widget.material?.name ?? '');
    _overallPriceCtrl = TextEditingController(
      text:
          widget.material?.totalSpend.toString() ??
          widget.material?.price.toString() ??
          '',
    );
    _supplierCtrl = TextEditingController(
      text: widget.material?.supplier ?? '',
    );
    receiptPath = widget.material?.receiptPath;

    if (widget.material != null) {
      if (widget.material!.items.isNotEmpty) {
        _products = List.from(widget.material!.items);
      } else {
        // legacy material item, convert to a product item
        _products = [
          MaterialProduct(
            name: widget.material!.name,
            quantity: widget.material!.quantity,
            price: widget.material!.price,
          ),
        ];
      }
    } else {
      _products = [MaterialProduct(name: '', quantity: 1)];
    }
  }

  @override
  void dispose() {
    _receiptNameCtrl.dispose();
    _overallPriceCtrl.dispose();
    _supplierCtrl.dispose();
    _nameFocus.dispose();
    _supplierFocus.dispose();
    _priceFocus.dispose();
    super.dispose();
  }

  void _addProduct() {
    setState(() {
      _products.add(MaterialProduct(name: '', quantity: 1));
    });
  }

  void _removeProduct(int index) {
    if (_products.length > 1) {
      setState(() {
        _products.removeAt(index);
      });
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final formValid = AppFormHelpers.validateAndFocusFirstInvalid(
      _formKey,
      [
        (
          node: _nameFocus,
          isInvalid: () =>
              AppValidators.catalogName(
                _receiptNameCtrl.text,
                label: 'Record name',
              ) !=
              null,
        ),
        (
          node: _supplierFocus,
          isInvalid: () =>
              AppValidators.catalogName(
                _supplierCtrl.text,
                label: 'Supplier',
                required: false,
              ) !=
              null,
        ),
        (
          node: _priceFocus,
          isInvalid: () =>
              AppValidators.moneyAmount(
                _overallPriceCtrl.text,
                label: 'Overall price',
              ) !=
              null,
        ),
      ],
    );
    if (_products.isEmpty) {
      setState(() => _productsError = 'Add at least one product');
      return;
    }
    if (!formValid) return;

    setState(() {
      _isSaving = true;
      _productsError = null;
    });

    final data = AppData.instance;
    final overallPrice =
        double.tryParse(_overallPriceCtrl.text.trim().replaceAll(',', '')) ??
        0.0;

    // Distribute total quantity (if needed by legacy fields)
    final cleanName = AppValidators.collapseSpaces(_receiptNameCtrl.text);
    final cleanSupplier = AppValidators.collapseSpaces(_supplierCtrl.text);
    for (final item in _products) {
      item.name = AppValidators.collapseSpaces(item.name);
    }
    int totalQty = _products.fold(0, (sum, item) => sum + item.quantity);

    final recordId =
        widget.material?.id ?? 'mat_${DateTime.now().millisecondsSinceEpoch}';
    final oldReceiptPath = widget.material?.receiptPath;
    var finalReceiptPath = receiptPath;
    String? uploadedStoragePath;

    if (_pendingReceiptBytes != null) {
      final uploadRes = await data.uploadReceiptPhoto(
        recordId,
        _pendingReceiptBytes!,
      );
      if (!mounted) return;
      if (uploadRes.error != null || uploadRes.path == null) {
        setState(() => _isSaving = false);
        AppSnackbar.showError(
          context,
          uploadRes.error ?? 'Could not upload receipt photo.',
        );
        return;
      }
      uploadedStoragePath = uploadRes.path;
      finalReceiptPath = uploadedStoragePath;
    }

    String? err;
    if (widget.material == null) {
      err = await data.addMaterial(
        MaterialItem(
          id: recordId,
          name: cleanName,
          supplier: cleanSupplier,
          price: 0.0, // We use totalSpend instead
          totalSpend: overallPrice,
          quantity: totalQty,
          receiptPath: finalReceiptPath,
          items: _products,
        ),
      );
    } else {
      final material = widget.material!;
      final prevName = material.name;
      final prevSupplier = material.supplier;
      final prevSpend = material.totalSpend;
      final prevQty = material.quantity;
      final prevReceipt = material.receiptPath;
      final prevItems = List<MaterialProduct>.from(material.items);

      material.name = cleanName;
      material.supplier = cleanSupplier;
      material.totalSpend = overallPrice;
      material.quantity = totalQty;
      material.receiptPath = finalReceiptPath;
      material.items = _products;
      err = await data.updateMaterial(material);
      if (err != null) {
        material.name = prevName;
        material.supplier = prevSupplier;
        material.totalSpend = prevSpend;
        material.quantity = prevQty;
        material.receiptPath = prevReceipt;
        material.items = prevItems;
      }
    }

    if (err != null) {
      if (uploadedStoragePath != null) {
        await data.deleteReceiptPhoto(uploadedStoragePath);
      }
      if (!mounted) return;
      setState(() => _isSaving = false);
      AppSnackbar.showError(context, err);
      return;
    }

    if (widget.material != null &&
        AppData.isStorageReceiptPath(oldReceiptPath) &&
        finalReceiptPath != oldReceiptPath) {
      await data.deleteReceiptPhoto(oldReceiptPath);
    }

    if (!mounted) return;
    AppSnackbar.showSuccess(context, '$cleanName saved.');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.ofBackground(context),
      body: Column(
        children: [
          TmdsHeader(
            title: widget.material != null
                ? 'Edit material record'
                : 'Add material record',
            showBack: true,
          ),
          Expanded(
            child: PageContainer(
              maxWidth: 600,
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(AppSpacing.pagePad),
                  children: [
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Receipt details',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          const FormRequiredLegend(),
                          TextFormField(
                            controller: _receiptNameCtrl,
                            focusNode: _nameFocus,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            maxLength: 80,
                            buildCounter: AppFormHelpers.buildCounterNearLimit,
                            decoration: const InputDecoration(
                              labelText: 'Receipt / Record Name *',
                              hintText: 'e.g. Hardware Store Supplies',
                            ),
                            validator: (v) => AppValidators.catalogName(
                              v,
                              label: 'Record name',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _supplierCtrl,
                            focusNode: _supplierFocus,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            maxLength: 80,
                            buildCounter: AppFormHelpers.buildCounterNearLimit,
                            decoration: const InputDecoration(
                              labelText: 'Supplier (Optional)',
                              hintText: 'e.g. Ace Hardware',
                            ),
                            validator: (v) => AppValidators.catalogName(
                              v,
                              label: 'Supplier',
                              required: false,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _overallPriceCtrl,
                            focusNode: _priceFocus,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                            textInputAction: TextInputAction.next,
                            inputFormatters: AppFormatters.decimalMoney(),
                            decoration: const InputDecoration(
                              labelText: 'Overall Price (₱) *',
                              hintText: 'e.g. 1500',
                            ),
                            validator: (v) => AppValidators.moneyAmount(
                              v,
                              label: 'Overall price',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Receipt photo',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Icon(
                        Icons.photo_library_outlined,
                        color: AppColors.ofMaroonAccent(context),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Add receipt photo',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              'Choose an image from your device (optional)',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (receiptPath != null) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            showAppDialog<void>(
                              context: context,
                              title: 'Receipt photo',
                              icon: Icons.receipt_long_outlined,
                              content: (ctx) => Center(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.r16,
                                  ),
                                  child: _pendingReceiptBytes != null
                                      ? Image.memory(
                                          _pendingReceiptBytes!,
                                          fit: BoxFit.contain,
                                        )
                                      : ReceiptImage(
                                          path: receiptPath!,
                                          fit: BoxFit.contain,
                                        ),
                                ),
                              ),
                              actions: [
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 48),
                                  ),
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Close'),
                                ),
                              ],
                            );
                          },
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.r12),
                            child: _pendingReceiptBytes != null
                                ? Image.memory(
                                    _pendingReceiptBytes!,
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.cover,
                                  )
                                : ReceiptImage(
                                    path: receiptPath!,
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.cover,
                                    compact: true,
                                  ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          tooltip: 'Remove photo',
                          onPressed: () => setState(() {
                            receiptPath = null;
                            _pendingReceiptBytes = null;
                            _photoError = null;
                          }),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton.icon(
                    onPressed: () async {
                      try {
                        final picker = ImagePicker();
                        final image = await picker.pickImage(
                          source: ImageSource.gallery,
                          maxWidth: 1600,
                          imageQuality: 80,
                        );
                        if (image == null || !context.mounted) return;
                        final bytes = await image.readAsBytes();
                        final err = AppValidators.receiptPhotoFile(
                          image.name,
                          bytes.length,
                        );
                        if (!context.mounted) return;
                        if (err != null) {
                          setState(() => _photoError = err);
                          AppSnackbar.showError(context, err);
                          return;
                        }
                        setState(() {
                          _pendingReceiptBytes = bytes;
                          receiptPath = image.path;
                          _photoError = null;
                        });
                      } catch (_) {
                        if (!context.mounted) return;
                        const msg = 'Could not load the selected image.';
                        setState(() => _photoError = msg);
                        AppSnackbar.showError(context, msg);
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.isDark(context)
                          ? AppColors.burgundy
                          : Colors.white,
                      foregroundColor: AppColors.isDark(context)
                          ? Colors.white
                          : AppColors.burgundy,
                      side: AppColors.isDark(context)
                          ? BorderSide.none
                          : const BorderSide(
                              color: AppColors.burgundy,
                              width: 1.5,
                            ),
                    ),
                    icon: const Icon(Icons.image_outlined, size: 20),
                    label: Text(
                      receiptPath == null ? 'Choose receipt' : 'Change receipt',
                    ),
                  ),
                if (_photoError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _photoError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.danger,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Products included',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.md),
                for (int index = 0; index < _products.length; index++) ...[
                  if (index > 0) const SizedBox(height: AppSpacing.md),
                  Builder(
                    builder: (context) {
                      final p = _products[index];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextFormField(
                              initialValue: p.name,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              maxLength: 80,
                              buildCounter:
                                  AppFormHelpers.buildCounterNearLimit,
                              decoration: const InputDecoration(
                                labelText: 'Product Name *',
                                hintText: 'Item name',
                              ),
                              onChanged: (val) => p.name = val,
                              validator: (v) =>
                                  AppValidators.uniqueProductName(
                                    v,
                                    index,
                                    _products.map((e) => e.name).toList(),
                                  ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            flex: 1,
                            child: TextFormField(
                              initialValue: p.quantity.toString(),
                              keyboardType: TextInputType.number,
                              inputFormatters: AppFormatters.digitsOnly(
                                maxLength: 5,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Qty *',
                                hintText: 'Qty',
                              ),
                              onChanged: (val) =>
                                  p.quantity = int.tryParse(val) ?? 1,
                              validator: (v) =>
                                  AppValidators.quantity(v, label: 'Qty'),
                            ),
                          ),
                          if (_products.length > 1) ...[
                            const SizedBox(width: AppSpacing.xs),
                            IconButton(
                              tooltip: 'Remove product',
                              icon: const Icon(
                                Icons.remove_circle_outline,
                                color: AppColors.danger,
                              ),
                              onPressed: () => _removeProduct(index),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
                if (_productsError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _productsError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.danger,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () {
                      _addProduct();
                      if (_productsError != null) {
                        setState(() => _productsError = null);
                      }
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Add product'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          FilledButton(
            onPressed: _isSaving ? null : _save,
            child: const Text('Save Material Record'),
          ),
          const SizedBox(height: 32),
        ],
      ),
    ),
    ),
          ),
        ],
      ),
    );
  }
}
