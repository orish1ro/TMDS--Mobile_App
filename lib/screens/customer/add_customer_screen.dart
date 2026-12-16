import 'package:tmds_app/core/utils/currency_format.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../models/customer_booking.dart';
import '../../models/employee.dart';
import '../../models/service_item.dart';
import '../../services/app_data.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_dropdown_field.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/form_helpers.dart';
import '../../widgets/money_text.dart';
import '../../widgets/page_container.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/tmds_header.dart';

class AddCustomerScreen extends StatefulWidget {
  const AddCustomerScreen({super.key, this.booking});

  final CustomerBooking? booking;

  @override
  State<AddCustomerScreen> createState() => _AddCustomerScreenState();
}

class _AddCustomerScreenState extends State<AddCustomerScreen> {
  // Two-step customer and service form.
  int _currentStep = 0;
  final _formKeyCustomer = GlobalKey<FormState>();
  final _formKeyServices = GlobalKey<FormState>();

  // Focus nodes for scrolling/focusing the first invalid field on Step 1
  final _nameFocusNode = FocusNode();
  final _phoneFocusNode = FocusNode();
  final _addressFocusNode = FocusNode();
  final _customBrandFocusNode = FocusNode();
  final _customModelFocusNode = FocusNode();
  final _plateFocusNode = FocusNode();
  final _colorFocusNode = FocusNode();
  final _notesFocusNode = FocusNode();

  // Step 1: Customer Details (Data preserved across steps!)
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _plateController = TextEditingController();
  final _colorController = TextEditingController();
  final _notesController = TextEditingController();
  final _customBrandController = TextEditingController();
  final _customModelController = TextEditingController();

  String? _selectedBrand;
  String? _selectedModel;
  DateTime _bookingDate = _dateOnly(DateTime.now());
  bool _isSaving = false;
  String? _servicesError;

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static String _formatShortDate(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  static String _formatFullDate(DateTime dt) {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${weekdays[dt.weekday - 1]}, ${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  Future<void> _pickBookingDate() async {
    final now = DateTime.now();
    final today = _dateOnly(now);
    final firstDate = DateTime(2020);
    final lastDate = DateTime(today.year + 1, today.month, today.day);
    final initial = _bookingDate.isBefore(firstDate)
        ? firstDate
        : (_bookingDate.isAfter(lastDate) ? lastDate : _bookingDate);

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked != null && mounted) {
      setState(() => _bookingDate = _dateOnly(picked));
    }
  }

  // Step 2: Services Details (Starts empty until admin adds them)
  final List<ServiceItem> _selectedServices = [];
  late final TextEditingController _paymentInputController;

  void _onAppDataChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    AppData.instance.addListener(_onAppDataChanged);
    final b = widget.booking;
    if (b != null) {
      _bookingDate = _dateOnly(b.bookingDate);
      _nameController.text = b.customerName;
      _phoneController.text = b.phone;
      _addressController.text = b.address;
      _plateController.text = b.plateNumber;
      _colorController.text = b.color;
      _notesController.text = b.notes;
      _paymentInputController = TextEditingController(
        text: b.actualAmountPaid.toCurrency(),
      );

      final brands = AppData.instance.vehicleBrands;
      final matchedBrand = brands.cast<String?>().firstWhere(
        (item) => item!.toLowerCase() == b.brand.trim().toLowerCase(),
        orElse: () => null,
      );
      if (matchedBrand != null) {
        _selectedBrand = matchedBrand;
      } else if (b.brand.isNotEmpty) {
        _selectedBrand = 'Other';
        _customBrandController.text = b.brand;
      }

      final models = AppData.instance.modelsForBrand(_selectedBrand);
      final matchedModel = models.cast<String?>().firstWhere(
        (item) => item!.toLowerCase() == b.model.trim().toLowerCase(),
        orElse: () => null,
      );
      if (matchedModel != null) {
        _selectedModel = matchedModel;
      } else if (b.model.isNotEmpty) {
        _selectedModel = 'Other';
        _customModelController.text = b.model;
      }

      _selectedServices.addAll(b.services);
    } else {
      _bookingDate = _dateOnly(DateTime.now());
      _paymentInputController = TextEditingController(text: '0');
    }
  }

  @override
  void dispose() {
    AppData.instance.removeListener(_onAppDataChanged);
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _plateController.dispose();
    _colorController.dispose();
    _notesController.dispose();
    _customBrandController.dispose();
    _customModelController.dispose();
    _paymentInputController.dispose();
    _nameFocusNode.dispose();
    _phoneFocusNode.dispose();
    _addressFocusNode.dispose();
    _customBrandFocusNode.dispose();
    _customModelFocusNode.dispose();
    _plateFocusNode.dispose();
    _colorFocusNode.dispose();
    _notesFocusNode.dispose();
    super.dispose();
  }

  bool _validateCustomerStepAndFocus() {
    final isBrandOther =
        _selectedBrand == 'Other' || _selectedBrand == 'Others';
    final isModelOther =
        _selectedModel == 'Other' || _selectedModel == 'Others';

    return AppFormHelpers.validateAndFocusFirstInvalid(
      _formKeyCustomer,
      [
        (
          node: _nameFocusNode,
          isInvalid: () =>
              AppValidators.personName(
                _nameController.text,
                label: 'Customer name',
              ) !=
              null,
        ),
        (
          node: _phoneFocusNode,
          isInvalid: () =>
              AppValidators.phMobile(_phoneController.text, required: true) !=
              null,
        ),
        (
          node: _addressFocusNode,
          isInvalid: () =>
              AppValidators.optionalText(
                _addressController.text,
                maxLength: 200,
                label: 'Home address',
              ) !=
              null,
        ),
        if (isBrandOther)
          (
            node: _customBrandFocusNode,
            isInvalid: () =>
                AppValidators.vehiclePart(
                  _customBrandController.text,
                  label: 'Custom make',
                  required: true,
                ) !=
                null,
          ),
        if (isModelOther)
          (
            node: _customModelFocusNode,
            isInvalid: () =>
                AppValidators.vehiclePart(
                  _customModelController.text,
                  label: 'Custom model',
                  required: true,
                ) !=
                null,
          ),
        (
          node: _plateFocusNode,
          isInvalid: () => AppValidators.phPlate(_plateController.text) != null,
        ),
        (
          node: _colorFocusNode,
          isInvalid: () =>
              AppValidators.vehiclePart(
                _colorController.text,
                label: 'Color',
                required: false,
              ) !=
              null,
        ),
        (
          node: _notesFocusNode,
          isInvalid: () =>
              AppValidators.optionalText(
                _notesController.text,
                maxLength: 500,
                label: 'Notes',
              ) !=
              null,
        ),
      ],
    );
  }

  double get totalDue =>
      _selectedServices.fold(0.0, (sum, item) => sum + item.price);

  double get suggestedDownPayment => totalDue * 0.50;

  double get enteredPayment =>
      double.tryParse(_paymentInputController.text.replaceAll(',', '')) ?? 0.0;

  double get remainingBalance {
    final bal = totalDue - enteredPayment;
    return bal < 0 ? 0 : bal;
  }

  String get calculatedServiceStatus {
    if (!CustomerBooking.isHalfPaidCents(
      paid: enteredPayment,
      total: totalDue,
    )) {
      return 'Pending';
    }
    return 'Working';
  }

  String get calculatedPaymentStatus {
    if (enteredPayment <= 0) return 'Unpaid';
    if (remainingBalance <= 0) return 'Fully Paid';
    return 'Partially Paid';
  }

  void _onBrandChanged(String? brand) {
    setState(() {
      _selectedBrand = brand;
      _customModelController.clear();
      if (brand == 'Other' || brand == 'Others') {
        _selectedModel = 'Other';
      } else {
        _selectedModel = null;
      }
    });
  }

  void _handleBackNavigation() {
    if (_currentStep > 0) {
      setState(() => _currentStep--);
    } else {
      Navigator.pop(context);
    }
  }

  void _openAddServiceDialog() {
    final serviceFormKey = GlobalKey<FormState>();
    final nameFocus = FocusNode();
    final priceFocus = FocusNode();
    final customWorkerFocus = FocusNode();
    bool isAddingService = false;
    String? selectedMasterServiceId;
    final customNameController = TextEditingController();
    final customPriceController = TextEditingController();
    final customWorkerController = TextEditingController();
    String? assignedEmpName;
    String selectedRoleFilter = 'All roles';

    final masterServices = AppData.instance.masterServices
        .where((s) => s.active)
        .toList();
    final employees = AppData.instance.employees
        .where((e) => e.active)
        .toList();

    showAppBottomSheet(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final availableRoles = [
              'All roles',
              ...employees.map((e) => e.role).toSet(),
            ];

            final filteredEmployees = employees.where((emp) {
              if (selectedRoleFilter == 'All roles') return true;
              return emp.role.toLowerCase().contains(
                selectedRoleFilter.toLowerCase(),
              );
            }).toList();

            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.78,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Add service',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(dialogCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Flexible(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      child: Form(
                        key: serviceFormKey,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                      const FormRequiredLegend(),
                      // Quick choose from Master Services Catalog
                      if (masterServices.isNotEmpty) ...[
                        Text(
                          'Select from Master Services',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        AppDropdownField<String>(
                          value: selectedMasterServiceId,
                          hint: 'Choose standard service...',
                          label: 'Master service',
                          prefixIcon: Icons.miscellaneous_services_outlined,
                          items: [
                            ...masterServices.map((ms) {
                              return DropdownMenuItem(
                                value: ms.id,
                                child: Text(
                                  '${ms.name} (₱${ms.defaultPrice.toCurrency()})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }),
                            const DropdownMenuItem(
                              value: 'other_service',
                              child: Text('Others (Type Custom Service...)'),
                            ),
                          ],
                          onChanged: (id) {
                            if (id == 'other_service') {
                              setDialogState(() {
                                selectedMasterServiceId = 'other_service';
                                customNameController.clear();
                                customPriceController.clear();
                              });
                            } else if (id != null) {
                              final ms = masterServices.firstWhere(
                                (item) => item.id == id,
                              );
                              setDialogState(() {
                                selectedMasterServiceId = id;
                                customNameController.text = ms.name;
                                customPriceController.text = ms.defaultPrice
                                    .toCurrency();
                                // Suggest employee category filter
                                if (ms.category.toLowerCase().contains(
                                  'detailer',
                                )) {
                                  selectedRoleFilter = availableRoles
                                      .firstWhere(
                                        (r) => r.toLowerCase().contains(
                                          'detailer',
                                        ),
                                        orElse: () => 'All roles',
                                      );
                                } else if (ms.category.toLowerCase().contains(
                                  'painter',
                                )) {
                                  selectedRoleFilter = availableRoles
                                      .firstWhere(
                                        (r) =>
                                            r.toLowerCase().contains('painter'),
                                        orElse: () => 'All roles',
                                      );
                                }
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Box where user can type when "Others" is selected or when entering custom service
                      if (selectedMasterServiceId == 'other_service') ...[
                        Text(
                          'Specify Custom Service Name *',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.burgundy,
                              ),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: customNameController,
                          focusNode: nameFocus,
                          autofocus: true,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          maxLength: 80,
                          buildCounter: AppFormHelpers.buildCounterNearLimit,
                          decoration: const InputDecoration(
                            hintText: 'Type custom service name here...',
                            prefixIcon: Icon(
                              Icons.edit,
                              size: 18,
                              color: AppColors.burgundy,
                            ),
                          ),
                          validator: (v) =>
                              AppValidators.catalogName(v, label: 'Service name'),
                        ),
                        const SizedBox(height: 14),
                      ] else ...[
                        // Service Name
                        Text(
                          'Service Name *',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: customNameController,
                          focusNode: nameFocus,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          maxLength: 80,
                          buildCounter: AppFormHelpers.buildCounterNearLimit,
                          decoration: const InputDecoration(
                            hintText: 'e.g. Detailing, Full Body Paint...',
                          ),
                          validator: (v) =>
                              AppValidators.catalogName(v, label: 'Service name'),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Service Price (Snapshot)
                      Text(
                        'Service Price Snapshot (₱) *',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: customPriceController,
                        focusNode: priceFocus,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: assignedEmpName == 'other_worker'
                            ? TextInputAction.next
                            : TextInputAction.done,
                        inputFormatters: AppFormatters.decimalMoney(),
                        decoration: const InputDecoration(
                          prefixText: '₱ ',
                          hintText: '0.00',
                        ),
                        validator: (v) => AppValidators.moneyAmount(
                          v,
                          label: 'Service price',
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 6),

                      // Assigned Employee Section (No "Main Worker" - individual per service)
                      Text(
                        'Assigned Employee (Per Service)',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Filter employee by role and select the specific worker for this job:',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 8),

                      AppDropdownField<String>(
                        value: selectedRoleFilter,
                        label: 'Filter role',
                        prefixIcon: Icons.filter_alt_outlined,
                        items: availableRoles
                            .map(
                              (role) => DropdownMenuItem(
                                value: role,
                                child: Text(role),
                              ),
                            )
                            .toList(),
                        onChanged: (value) => setDialogState(() {
                          selectedRoleFilter = value ?? 'All roles';
                          assignedEmpName = null;
                        }),
                      ),
                      const SizedBox(height: 10),

                      if (filteredEmployees.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.sm,
                          ),
                          child: Text(
                            'No employees found for this role. Add employees in the Employees section or select Others.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        )
                      else
                        AppDropdownField<String>(
                          value: assignedEmpName,
                          label: 'Assigned employee',
                          hint: 'Select Assigned Employee',
                          prefixIcon: Icons.person_outline,
                          items: [
                            ...filteredEmployees.map((emp) {
                              return DropdownMenuItem(
                                value: emp.name,
                                child: Text(
                                  '${emp.name} (${emp.role})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }),
                            const DropdownMenuItem(
                              value: 'other_worker',
                              child: Text(
                                'Others (Type custom worker name...)',
                              ),
                            ),
                          ],
                          onChanged: (val) =>
                              setDialogState(() => assignedEmpName = val),
                        ),

                      // Box where user can type custom worker name if "Others" selected
                      if (assignedEmpName == 'other_worker') ...[
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: customWorkerController,
                          focusNode: customWorkerFocus,
                          autofocus: true,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.done,
                          maxLength: 60,
                          buildCounter: AppFormHelpers.buildCounterNearLimit,
                          decoration: const InputDecoration(
                            labelText: 'Specify Custom Worker Name *',
                            hintText: 'Enter worker name',
                            prefixIcon: Icon(Icons.badge_outlined),
                          ),
                          validator: (v) {
                            if (assignedEmpName == 'other_worker') {
                              return AppValidators.personName(
                                v,
                                label: 'Custom worker name',
                              );
                            }
                            return null;
                          },
                        ),
                      ],

                      const SizedBox(height: 14),

                      // Live Commission Preview
                      Builder(
                        builder: (ctx) {
                          final p =
                              double.tryParse(
                                customPriceController.text.trim().replaceAll(
                                  ',',
                                  '',
                                ),
                              ) ??
                              0.0;
                          final empShare = p * 0.40;
                          final ownerShare = p * 0.60;
                          final theme = Theme.of(context);
                          return Container(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              color: AppColors.ofField(context),
                              borderRadius: BorderRadius.circular(AppRadius.r12),
                              border: Border.all(
                                color: AppColors.ofBorder(context),
                              ),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Employee Share (40%):',
                                      style: theme.textTheme.labelMedium,
                                    ),
                                    MoneyText(
                                      empShare,
                                      style: theme.textTheme.labelMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.ofMaroonAccent(
                                          context,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Owner Share (60%):',
                                      style: theme.textTheme.labelMedium,
                                    ),
                                    MoneyText(
                                      ownerShare,
                                      style: theme.textTheme.labelMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.ofInk(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(dialogCtx),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.ofMuted(context),
                            side: BorderSide(
                              color: AppColors.ofBorder(context),
                            ),
                          ),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          onPressed: isAddingService
                              ? null
                              : () {
                                  final valid =
                                      AppFormHelpers.validateAndFocusFirstInvalid(
                                        serviceFormKey,
                                        [
                                          (
                                            node: nameFocus,
                                            isInvalid: () =>
                                                AppValidators.catalogName(
                                                  customNameController.text,
                                                  label: 'Service name',
                                                ) !=
                                                null,
                                          ),
                                          (
                                            node: priceFocus,
                                            isInvalid: () =>
                                                AppValidators.moneyAmount(
                                                  customPriceController.text,
                                                  label: 'Service price',
                                                ) !=
                                                null,
                                          ),
                                          if (assignedEmpName == 'other_worker')
                                            (
                                              node: customWorkerFocus,
                                              isInvalid: () =>
                                                  AppValidators.personName(
                                                    customWorkerController.text,
                                                    label: 'Custom worker name',
                                                  ) !=
                                                  null,
                                            ),
                                        ],
                                      );
                                  if (!valid) return;
                                  setDialogState(() => isAddingService = true);
                                  final name = AppValidators.collapseSpaces(
                                    customNameController.text,
                                  );
                                  final price =
                                      double.tryParse(
                                        customPriceController.text
                                            .trim()
                                            .replaceAll(',', ''),
                                      ) ??
                                      0.0;

                                  final worker =
                                      (assignedEmpName == 'other_worker' &&
                                          customWorkerController.text
                                              .trim()
                                              .isNotEmpty)
                                      ? AppValidators.normalizePersonName(
                                          customWorkerController.text,
                                        )
                                      : (assignedEmpName == null ||
                                              assignedEmpName == 'other_worker'
                                          ? ''
                                          : assignedEmpName!);

                                  final empRole = worker.isEmpty
                                      ? ''
                                      : employees
                                            .firstWhere(
                                              (e) => e.name == worker,
                                              orElse: () => Employee(
                                                name: '',
                                                role: 'Specialist',
                                                phone: '',
                                              ),
                                            )
                                            .role;

                                  setState(() {
                                    _servicesError = null;
                                    _selectedServices.add(
                                      ServiceItem(
                                        id: 'srv_${DateTime.now().millisecondsSinceEpoch}',
                                        name: name,
                                        price: price,
                                        assignedEmployee: worker,
                                        employeeRole: empRole,
                                        commissionRate: 0.40,
                                        commissionPaid: false,
                                      ),
                                    );
                                  });
                                  Navigator.pop(dialogCtx);
                                },
                          child: const Text('Add Service'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _saveCustomerAndServices() async {
    if (_isSaving) return;
    final isBrandOther =
        _selectedBrand == 'Other' || _selectedBrand == 'Others';
    final isModelOther =
        _selectedModel == 'Other' || _selectedModel == 'Others';

    final step1Valid =
        AppValidators.personName(
              _nameController.text,
              label: 'Customer name',
            ) ==
            null &&
        AppValidators.phMobile(_phoneController.text, required: true) == null &&
        AppValidators.optionalText(
              _addressController.text,
              maxLength: 200,
              label: 'Home address',
            ) ==
            null &&
        AppValidators.requiredSelection(
              _selectedBrand,
              message: 'Select a vehicle make',
            ) ==
            null &&
        (!isBrandOther ||
            AppValidators.vehiclePart(
                  _customBrandController.text,
                  label: 'Custom make',
                  required: true,
                ) ==
                null) &&
        AppValidators.requiredSelection(
              _selectedModel,
              message: 'Select a vehicle model',
            ) ==
            null &&
        (!isModelOther ||
            AppValidators.vehiclePart(
                  _customModelController.text,
                  label: 'Custom model',
                  required: true,
                ) ==
                null) &&
        AppValidators.phPlate(_plateController.text) == null &&
        AppValidators.vehiclePart(
              _colorController.text,
              label: 'Color',
              required: false,
            ) ==
            null &&
        AppValidators.optionalText(
              _notesController.text,
              maxLength: 500,
              label: 'Notes',
            ) ==
            null;

    if (!step1Valid) {
      if (_currentStep != 0) {
        setState(() => _currentStep = 0);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _validateCustomerStepAndFocus();
        });
      } else {
        _validateCustomerStepAndFocus();
      }
      return;
    }

    if (_selectedServices.isEmpty) {
      setState(() {
        _servicesError = 'Add at least one service before saving';
        _currentStep = 1;
      });
      AppSnackbar.showWarning(
        context,
        'Please add at least one service before saving. Services start empty until you add them.',
      );
      return;
    }

    if (_currentStep == 1 &&
        !(_formKeyServices.currentState?.validate() ?? true)) {
      return;
    }

    if (enteredPayment < 0) {
      AppSnackbar.showError(context, 'Payment amount cannot be negative.');
      return;
    }

    if (enteredPayment > totalDue) {
      AppSnackbar.showError(
        context,
        'Payment amount (₱${enteredPayment.toCurrency()}) cannot exceed total amount due (₱${totalDue.toCurrency()}).',
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _servicesError = null;
    });

    try {
      final finalBrand =
          isBrandOther && _customBrandController.text.trim().isNotEmpty
          ? AppValidators.collapseSpaces(_customBrandController.text)
          : (_selectedBrand ?? '');
      final finalModel =
          isModelOther && _customModelController.text.trim().isNotEmpty
          ? AppValidators.collapseSpaces(_customModelController.text)
          : (_selectedModel ?? '');

      final cleanName = AppValidators.normalizePersonName(_nameController.text);
      final cleanPhone = AppValidators.normalizePhMobile(_phoneController.text);
      final cleanAddress = AppValidators.collapseSpaces(
        _addressController.text,
      );
      final cleanPlate = AppValidators.normalizePlate(_plateController.text);
      final cleanColor = AppValidators.collapseSpaces(_colorController.text);
      final cleanNotes = _notesController.text.trim();

      final existing = widget.booking;
      if (existing != null) {
        final prevSnapshot = CustomerBooking.fromMap(existing.toMap());
        existing.customerName = cleanName;
        existing.phone = cleanPhone;
        existing.address = cleanAddress;
        existing.brand = finalBrand;
        existing.model = finalModel;
        existing.plateNumber = cleanPlate;
        existing.color = cleanColor;
        existing.notes = cleanNotes;
        existing.bookingDate = _bookingDate;
        existing.services = List.from(_selectedServices);
        if (enteredPayment > 0 && existing.actualAmountPaid == 0) {
          existing.recordPayment(
            enteredPayment,
            method: 'Cash',
            note: 'Initial Payment / Downpayment',
          );
        }
        final err = await AppData.instance.updateBooking(existing);
        if (!mounted) return;
        if (err != null) {
          existing.customerName = prevSnapshot.customerName;
          existing.phone = prevSnapshot.phone;
          existing.address = prevSnapshot.address;
          existing.brand = prevSnapshot.brand;
          existing.model = prevSnapshot.model;
          existing.plateNumber = prevSnapshot.plateNumber;
          existing.color = prevSnapshot.color;
          existing.notes = prevSnapshot.notes;
          existing.bookingDate = prevSnapshot.bookingDate;
          existing.services = prevSnapshot.services;
          existing.actualAmountPaid = prevSnapshot.actualAmountPaid;
          existing.paymentHistory = prevSnapshot.paymentHistory;
          setState(() => _isSaving = false);
          AppSnackbar.showError(context, err);
          return;
        }

        AppSnackbar.showSuccess(
          context,
          'Updated ${existing.customerName}.',
        );
      } else {
        final newBooking = CustomerBooking(
          id: 'book_${DateTime.now().millisecondsSinceEpoch}',
          customerName: cleanName,
          phone: cleanPhone,
          address: cleanAddress,
          brand: finalBrand,
          model: finalModel,
          plateNumber: cleanPlate,
          color: cleanColor,
          notes: cleanNotes,
          bookingDate: _bookingDate,
          services: List.from(_selectedServices),
          actualAmountPaid: 0.0,
          serviceStatus: calculatedServiceStatus,
          paymentStatus: calculatedPaymentStatus,
        );

        if (enteredPayment > 0) {
          newBooking.recordPayment(
            enteredPayment,
            method: 'Cash',
            note: 'Initial Payment / Downpayment',
          );
        }

        final err = await AppData.instance.addBooking(newBooking);
        if (!mounted) return;
        if (err != null) {
          setState(() => _isSaving = false);
          AppSnackbar.showError(context, err);
          return;
        }

        AppSnackbar.showSuccess(
          context,
          'Booking saved for ${newBooking.customerName}.',
        );
      }

      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        AppSnackbar.showError(context, 'Error saving customer booking: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _currentStep == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _currentStep > 0) {
          setState(() => _currentStep--);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.ofBackground(context),
        body: Column(
          children: [
            TmdsHeader(
              title: widget.booking != null ? 'Edit booking' : 'New booking',
              showBack: true,
              onBack: _handleBackNavigation,
            ),
            Expanded(
              child: PageContainer(
                maxWidth: 600,
                child: Column(
                  children: [
                    // Stepper: numbered circles 1 & 2 joined by a line
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.pagePad,
                        AppSpacing.lg,
                        AppSpacing.pagePad,
                        AppSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          _StepNode(
                            number: '1',
                            label: 'Customer',
                            isActive: _currentStep == 0,
                            isCompleted: _currentStep > 0,
                            onTap: () => setState(() => _currentStep = 0),
                          ),
                          Expanded(
                            child: Container(
                              height: 2,
                              margin: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                              ),
                              color: _currentStep > 0
                                  ? AppColors.burgundy
                                  : AppColors.fieldBorder,
                            ),
                          ),
                          _StepNode(
                            number: '2',
                            label: 'Services',
                            isActive: _currentStep == 1,
                            isCompleted: false,
                            onTap: () {
                              if (_currentStep == 0 &&
                                  _validateCustomerStepAndFocus()) {
                                setState(() => _currentStep = 1);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _currentStep == 0
                          ? _buildCustomerDetailsStep()
                          : _currentStep == 1
                          ? _buildServiceDetailsStep()
                          : _buildReviewSummaryStep(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _buildStickyBottomBar(context),
      ),
    );
  }

  Widget _buildStickyBottomBar(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.ofCard(context),
        border: Border(top: BorderSide(color: AppColors.ofBorder(context))),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.md,
            AppSpacing.xl,
            AppSpacing.md,
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: _currentStep == 0
                  ? (widget.booking != null
                        ? Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Back'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 2,
                                child: FilledButton(
                                  onPressed: _isSaving
                                      ? null
                                      : () {
                                          if (_validateCustomerStepAndFocus()) {
                                            _saveCustomerAndServices();
                                          }
                                        },
                                  child: const Text('Save'),
                                ),
                              ),
                            ],
                          )
                        : FilledButton.icon(
                            onPressed: () {
                              if (_validateCustomerStepAndFocus()) {
                                setState(() => _currentStep = 1);
                              }
                            },
                            icon: const Icon(Icons.arrow_forward, size: 18),
                            iconAlignment: IconAlignment.end,
                            label: const Text('Next step'),
                          ))
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Total', style: theme.textTheme.bodySmall),
                            MoneyText(
                              totalDue,
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: AppColors.burgundy,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () =>
                                    setState(() => _currentStep = 0),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.inkWarm,
                                  side: const BorderSide(
                                    color: AppColors.border,
                                  ),
                                ),
                                child: const Text('Back'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: FilledButton(
                                onPressed: _isSaving
                                    ? null
                                    : _saveCustomerAndServices,
                                child: const Text('Save booking'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================================
  // TAB 1: CUSTOMER DETAILS
  // ==========================================================
  Widget _buildCustomerDetailsStep() {
    final brands = AppData.instance.vehicleBrands;
    final currentModels = AppData.instance.modelsForBrand(_selectedBrand);
    final theme = Theme.of(context);

    return Form(
      key: _formKeyCustomer,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: [
          const FormRequiredLegend(),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Customer details', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _nameController,
                  focusNode: _nameFocusNode,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autofillHints: null,
                  enableSuggestions: false,
                  autocorrect: false,
                  maxLength: 60,
                  buildCounter: AppFormHelpers.buildCounterNearLimit,
                  decoration: const InputDecoration(
                    labelText: 'Customer full name *',
                    hintText: 'e.g. Ashuri Alonzo',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                  validator: (val) => AppValidators.personName(
                    val,
                    label: 'Customer name',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _phoneController,
                  focusNode: _phoneFocusNode,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autofillHints: null,
                  enableSuggestions: false,
                  autocorrect: false,
                  inputFormatters: AppFormatters.phMobile(),
                  decoration: const InputDecoration(
                    labelText: 'Phone number *',
                    hintText: 'e.g. 0912 345 6789',
                    helperText: 'PH mobile: 09XX XXX XXXX or +63 9XX XXX XXXX',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                  validator: (val) =>
                      AppValidators.phMobile(val, required: true),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _addressController,
                  focusNode: _addressFocusNode,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autofillHints: null,
                  enableSuggestions: false,
                  autocorrect: false,
                  maxLength: 200,
                  buildCounter: AppFormHelpers.buildCounterNearLimit,
                  decoration: const InputDecoration(
                    labelText: 'Home address (Optional)',
                    hintText: 'Enter home address',
                    prefixIcon: Icon(Icons.home_outlined),
                  ),
                  validator: (val) => AppValidators.optionalText(
                    val,
                    maxLength: 200,
                    label: 'Home address',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Vehicle details', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.md),
                AppDropdownField<String>(
                  value: _selectedBrand,
                  hint: 'Select make',
                  label: 'Make *',
                  sheetTitle: 'Select make',
                  showSearch: true,
                  prefixIcon: Icons.directions_car_outlined,
                  items: brands
                      .map(
                        (b) => DropdownMenuItem(
                          value: b,
                          child: Text(b),
                        ),
                      )
                      .toList(),
                  onChanged: _onBrandChanged,
                  onAddOption: (newBrand) async {
                    final err = await AppData.instance.addVehicleBrand(
                      newBrand,
                    );
                    if (err != null) return err;
                    final clean =
                        newBrand.trim().replaceAll(RegExp(r'\s+'), ' ');
                    final matched = AppData.instance.vehicleBrands.firstWhere(
                      (b) => b.toLowerCase() == clean.toLowerCase(),
                      orElse: () => clean,
                    );
                    _onBrandChanged(matched);
                    return null;
                  },
                  validator: (val) => AppValidators.requiredSelection(
                    val,
                    message: 'Select a vehicle make',
                  ),
                ),
                if (_selectedBrand == 'Other' ||
                    _selectedBrand == 'Others') ...[
                  const SizedBox(height: AppSpacing.sm),
                  TextFormField(
                    controller: _customBrandController,
                    focusNode: _customBrandFocusNode,
                    autofocus: true,
                    maxLength: 40,
                    buildCounter: AppFormHelpers.buildCounterNearLimit,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Custom Make *',
                      hintText: 'Enter make',
                    ),
                    validator: (val) => AppValidators.vehiclePart(
                      val,
                      label: 'Custom make',
                      required: true,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                AppDropdownField<String>(
                  key: ValueKey('model_$_selectedBrand'),
                  value: _selectedBrand == null
                      ? null
                      : (currentModels.contains(_selectedModel)
                            ? _selectedModel
                            : null),
                  hint: 'Select model',
                  label: 'Model *',
                  sheetTitle: 'Select model',
                  showSearch: true,
                  prefixIcon: Icons.directions_car_filled_outlined,
                  enabled: _selectedBrand != null,
                  disabledHelperText: 'Choose a make first',
                  items: _selectedBrand == null
                      ? const []
                      : currentModels
                            .map(
                              (m) => DropdownMenuItem(
                                value: m,
                                child: Text(m),
                              ),
                            )
                            .toList(),
                  onChanged: _selectedBrand == null
                      ? null
                      : (val) {
                          if (val != null) {
                            setState(() => _selectedModel = val);
                          }
                        },
                  onAddOption: _selectedBrand == null
                      ? null
                      : (newModel) async {
                          final err = await AppData.instance.addVehicleModel(
                            _selectedBrand!,
                            newModel,
                          );
                          if (err != null) return err;
                          final clean =
                              newModel.trim().replaceAll(RegExp(r'\s+'), ' ');
                          final matched = AppData.instance
                              .modelsForBrand(_selectedBrand)
                              .firstWhere(
                                (m) => m.toLowerCase() == clean.toLowerCase(),
                                orElse: () => clean,
                              );
                          setState(() => _selectedModel = matched);
                          return null;
                        },
                  validator: (val) => AppValidators.requiredSelection(
                    val,
                    message: 'Select a vehicle model',
                  ),
                ),
                if (_selectedModel == 'Other' ||
                    _selectedModel == 'Others') ...[
                  const SizedBox(height: AppSpacing.sm),
                  TextFormField(
                    controller: _customModelController,
                    focusNode: _customModelFocusNode,
                    autofocus: true,
                    maxLength: 40,
                    buildCounter: AppFormHelpers.buildCounterNearLimit,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Custom Model *',
                      hintText: 'Enter model',
                    ),
                    validator: (val) => AppValidators.vehiclePart(
                      val,
                      label: 'Custom model',
                      required: true,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _plateController,
                  focusNode: _plateFocusNode,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.next,
                  inputFormatters: AppFormatters.uppercasePlate(),
                  decoration: const InputDecoration(
                    labelText: 'Plate number (Optional)',
                    hintText: 'e.g. ABC 1234',
                    helperText: 'ABC 1234, 123 ABC, or 1234 AB',
                    helperMaxLines: 2,
                  ),
                  validator: AppValidators.phPlate,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _colorController,
                  focusNode: _colorFocusNode,
                  maxLength: 40,
                  buildCounter: AppFormHelpers.buildCounterNearLimit,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Color (Optional)',
                    hintText: 'e.g. Black',
                  ),
                  validator: (val) => AppValidators.vehiclePart(
                    val,
                    label: 'Color',
                    required: false,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          AppCard(
            child: TextFormField(
              controller: _notesController,
              focusNode: _notesFocusNode,
              maxLines: 2,
              maxLength: 500,
              buildCounter: AppFormHelpers.buildCounterNearLimit,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Special notes / Remarks (Optional)',
                hintText: 'Any specific instructions or customer notes...',
              ),
              validator: (val) => AppValidators.optionalText(
                val,
                maxLength: 500,
                label: 'Notes',
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          _buildBookingDateCard(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildBookingDateCard() {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = _dateOnly(now);
    final tomorrow = today.add(const Duration(days: 1));
    final isToday = _bookingDate == today;
    final isTomorrow = _bookingDate == tomorrow;
    final isCustom = !isToday && !isTomorrow;
    final isPast = _bookingDate.isBefore(today);

    Widget buildChip({
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: Material(
          color: selected ? AppColors.burgundy : AppColors.ofCard(context),
          borderRadius: BorderRadius.circular(AppRadius.r12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.r12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.r12),
                border: Border.all(
                  color: selected
                      ? AppColors.burgundy
                      : AppColors.ofBorder(context),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: selected
                      ? Colors.white
                      : AppColors.ofInk(context),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: AppColors.ofMaroonAccent(context),
              ),
              const SizedBox(width: 8),
              Text(
                'Booking date',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              buildChip(
                label: 'Today',
                selected: isToday,
                onTap: () => setState(() => _bookingDate = today),
              ),
              const SizedBox(width: 8),
              buildChip(
                label: 'Tomorrow',
                selected: isTomorrow,
                onTap: () => setState(() => _bookingDate = tomorrow),
              ),
              const SizedBox(width: 8),
              buildChip(
                label: isCustom ? _formatShortDate(_bookingDate) : 'Pick date',
                selected: isCustom,
                onTap: _pickBookingDate,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _formatFullDate(_bookingDate),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.ofMuted(context),
                ),
              ),
              if (isPast)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.isDark(context)
                        ? AppColors.darkWarningBg
                        : AppColors.warningBg,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    'Past date',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.isDark(context)
                          ? AppColors.darkWarningText
                          : AppColors.warningText,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // TAB 2: SERVICE DETAILS & DOWNPAYMENT
  // ==========================================================
  Widget _buildServiceDetailsStep() {
    final theme = Theme.of(context);
    return Form(
      key: _formKeyServices,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: [
        Text(
          'Services for your vehicle',
          style: theme.textTheme.displayMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Choose services and assign your crew.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        const FormRequiredLegend(),
        const SizedBox(height: AppSpacing.xs),

        // List of Selected Services
        AppCard(
          child: Column(
            children: [
              if (_selectedServices.isEmpty)
                const EmptyState(
                  icon: Icons.car_repair_outlined,
                  title: 'No services added yet',
                  hint: 'Tap "+ Add service" below to assign services and workers.',
                )
              else
                  ..._selectedServices.map(
                    (service) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.paper,
                          borderRadius: BorderRadius.circular(AppRadius.r12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    service.name,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    'Worker: ${service.assignedEmployee.isNotEmpty ? service.assignedEmployee : 'Unassigned'}'
                                    '${service.employeeRole.isNotEmpty ? ' (${service.employeeRole})' : ''}',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: AppColors.burgundy,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Employee 40%: ₱${service.employeeShare.toCurrency()} • Owner 60%: ₱${service.ownerShare.toCurrency()}',
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                MoneyText(
                                  service.price,
                                  style: theme.textTheme.titleMedium,
                                ),
                                IconButton(
                                  tooltip: 'Remove service',
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 20,
                                    color: AppColors.burgundy,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _selectedServices.remove(service);
                                    });
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const Divider(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total Due',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AppColors.burgundy,
                      ),
                    ),
                    MoneyText(
                      totalDue,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: AppColors.burgundy,
                      ),
                    ),
                  ],
                ),
                ],
              ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (_servicesError != null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(
              _servicesError!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.danger,
              ),
            ),
          ),
        ],
        FilledButton.icon(
          onPressed: _openAddServiceDialog,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add service'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.softBurgundy,
            foregroundColor: AppColors.burgundy,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // Downpayment Card
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '50% Downpayment Guide',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  MoneyText(
                    suggestedDownPayment,
                    style: theme.textTheme.titleSmall,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(
                      'Downpayment (Optional)',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  Expanded(
                    flex: 5,
                    child: TextFormField(
                      controller: _paymentInputController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textAlign: TextAlign.right,
                      textInputAction: TextInputAction.done,
                      inputFormatters: AppFormatters.decimalMoney(),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      decoration: const InputDecoration(
                        prefixText: '₱ ',
                        hintText: '0.00',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: 10,
                        ),
                      ),
                      validator: (v) => AppValidators.moneyAmount(
                        v,
                        label: 'Downpayment',
                        allowZero: true,
                        allowEmpty: true,
                        maxAllowed: totalDue,
                        maxErrorMessage:
                            'Cannot exceed total due (₱${totalDue.toCurrency()})',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.ofInk(context),
                      side: BorderSide(color: AppColors.ofBorder(context)),
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                    ),
                    onPressed: () {
                      setState(() => _paymentInputController.text = '0');
                    },
                    child: Text(
                      '₱0 (Pending)',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.ofInk(context),
                      ),
                    ),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.ofMaroonAccent(context),
                      backgroundColor: AppColors.ofSoftBurgundy(context),
                      side: BorderSide.none,
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        _paymentInputController.text = suggestedDownPayment
                            .toCurrency();
                      });
                    },
                    child: Text(
                      '50% (₱${suggestedDownPayment.toCurrency()})',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.burgundyDark,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: AppSpacing.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Remaining Balance',
                    style: theme.textTheme.bodySmall,
                  ),
                  MoneyText(
                    remainingBalance,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: remainingBalance > 0
                          ? AppColors.statusInProgressText
                          : AppColors.statusCompletedText,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Navigation moved to sticky bottom bar
        const SizedBox(height: 24),
      ],
      ),
    );
  }

  // ==========================================================
  // STEP 3: REVIEW / SUMMARY SCREEN BEFORE FINAL SAVE
  // ==========================================================
  Widget _buildReviewSummaryStep() {
    final theme = Theme.of(context);
    final totalEmpShare = _selectedServices.fold<double>(
      0.0,
      (sum, s) => sum + s.employeeShare,
    );
    final totalOwnerShare = _selectedServices.fold<double>(
      0.0,
      (sum, s) => sum + s.ownerShare,
    );

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        Text(
          'Please review the booking details before final saving:',
          style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpacing.md),

        // Customer & Vehicle Review Card
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.person_pin_outlined,
                    color: AppColors.burgundy,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'Customer & Vehicle',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
              const Divider(height: AppSpacing.xl),
              _summaryRow('Customer Name', _nameController.text.trim()),
              _summaryRow('Phone Number', _phoneController.text.trim()),
              if (_addressController.text.trim().isNotEmpty)
                _summaryRow('Address', _addressController.text.trim()),
              _summaryRow(
                'Vehicle',
                '$_selectedBrand $_selectedModel'
                    '${_plateController.text.isNotEmpty ? ' (${_plateController.text.trim()})' : ''}',
              ),
              if (_colorController.text.trim().isNotEmpty)
                _summaryRow('Color', _colorController.text.trim()),
              if (_notesController.text.trim().isNotEmpty)
                _summaryRow('Notes', _notesController.text.trim()),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Services & Commissions Breakdown Card
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.build_circle_outlined,
                    color: AppColors.burgundy,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'Services & Commission Breakdown',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
              const Divider(height: AppSpacing.xl),
              ..._selectedServices.map((service) {
                return Container(
                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.paper,
                    borderRadius: BorderRadius.circular(AppRadius.r12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              service.name,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          MoneyText(
                            service.price,
                            style: theme.textTheme.titleSmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Assigned: ${service.assignedEmployee.isNotEmpty ? service.assignedEmployee : 'Unassigned'}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.burgundy,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Employee Share (40%): ₱${service.employeeShare.toCurrency()}',
                            style: theme.textTheme.labelSmall,
                          ),
                          Text(
                            'Owner Share (60%): ₱${service.ownerShare.toCurrency()}',
                            style: theme.textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
              const Divider(height: AppSpacing.lg),
              _summaryRow(
                'Total Employee Share (40%)',
                '₱${totalEmpShare.toCurrency()}',
                highlight: true,
              ),
              _summaryRow(
                'Total Owner Share (60%)',
                '₱${totalOwnerShare.toCurrency()}',
                highlight: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Payment Summary Card
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.payment_outlined,
                    color: AppColors.burgundy,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'Payment Summary',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
              const Divider(height: AppSpacing.xl),
              _summaryRow(
                'Total Amount Due',
                '₱${totalDue.toCurrency()}',
              ),
              _summaryRow(
                'Initial Payment / Downpayment',
                '₱${enteredPayment.toCurrency()}',
              ),
              _summaryRow(
                'Remaining Balance',
                '₱${remainingBalance.toCurrency()}',
                highlight: remainingBalance > 0,
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Payment Status', style: theme.textTheme.bodySmall),
                  StatusBadge(calculatedPaymentStatus),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Service Status', style: theme.textTheme.bodySmall),
                  StatusBadge(calculatedServiceStatus),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),

        // Back to Edit & Final Save Buttons
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _currentStep = 1),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.inkWarm,
                  side: const BorderSide(color: AppColors.border),
                ),
                child: const Text('Back to edit'),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                onPressed: _saveCustomerAndServices,
                icon: const Icon(Icons.save_outlined, size: 20),
                label: const Text('Save booking'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }

  Widget _summaryRow(String label, String value, {bool highlight = false}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: theme.textTheme.titleSmall?.copyWith(
                color: highlight
                    ? AppColors.ofMaroonAccent(context)
                    : AppColors.ofInk(context),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepNode extends StatelessWidget {
  const _StepNode({
    required this.number,
    required this.label,
    required this.isActive,
    required this.isCompleted,
    required this.onTap,
  });

  final String number;
  final String label;
  final bool isActive;
  final bool isCompleted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final highlighted = isActive || isCompleted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.r12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isActive
                      ? AppColors.burgundy
                      : isCompleted
                      ? AppColors.ofSoftBurgundy(context)
                      : AppColors.ofCard(context),
                  border: Border.all(
                    color: highlighted
                        ? AppColors.ofMaroonAccent(context)
                        : AppColors.ofBorder(context),
                    width: 1.5,
                  ),
                ),
                child: isCompleted
                    ? Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: AppColors.ofMaroonAccent(context),
                      )
                    : Text(
                        number,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isActive
                              ? Colors.white
                              : AppColors.ofMuted(context),
                        ),
                      ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: highlighted
                      ? AppColors.ofMaroonAccent(context)
                      : AppColors.ofMuted(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

