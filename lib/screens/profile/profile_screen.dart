import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../services/app_data.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/form_helpers.dart';
import '../../widgets/page_container.dart';
import '../auth/login_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({this.embedded = false, super.key});

  final bool embedded;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String? _editedName;
  String? _editedEmail;
  String _editedPhone = '';

  String get _adminName {
    if (_editedName != null) return _editedName!;
    final p = AppData.instance.currentProfile;
    if (p != null && p.displayName.isNotEmpty) return p.displayName;
    final user = Supabase.instance.client.auth.currentUser;
    return user?.userMetadata?['full_name']?.toString() ??
        user?.email?.split('@').first ??
        'User';
  }

  String get _adminEmail {
    if (_editedEmail != null) return _editedEmail!;
    final p = AppData.instance.currentProfile;
    if (p != null && p.email.isNotEmpty) return p.email;
    return Supabase.instance.client.auth.currentUser?.email ?? '';
  }

  String get _adminPhone => _editedPhone;

  set _adminName(String val) => _editedName = val;
  set _adminEmail(String val) => _editedEmail = val;
  set _adminPhone(String val) => _editedPhone = val;

  void _showEditProfileDialog() {
    final nameController = TextEditingController(text: _adminName);
    final emailController = TextEditingController(text: _adminEmail);
    final phoneController = TextEditingController(text: _adminPhone);
    final nameFocus = FocusNode();
    final emailFocus = FocusNode();
    final phoneFocus = FocusNode();
    final formKey = GlobalKey<FormState>();
    bool isSaving = false;

    showAppDialog<void>(
      context: context,
      title: 'Edit profile',
      icon: Icons.edit_outlined,
      content: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Form(
          key: formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FormRequiredLegend(),
              TextFormField(
                controller: nameController,
                focusNode: nameFocus,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                maxLength: 60,
                buildCounter: AppFormHelpers.buildCounterNearLimit,
                decoration: const InputDecoration(
                  labelText: 'Full Name *',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) =>
                    AppValidators.personName(v, label: 'Full Name'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: emailController,
                focusNode: emailFocus,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Email Address *',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: AppValidators.email,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: phoneController,
                focusNode: phoneFocus,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.telephoneNumber],
                inputFormatters: AppFormatters.phMobile(),
                decoration: const InputDecoration(
                  labelText: 'Phone Number (Optional)',
                  helperText: 'Format: 0912 345 6789 (or clear)',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (v) => AppValidators.phMobile(
                  v,
                  required: false,
                  optionalHint: ' (or clear to leave blank)',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            if (!isSaving) Navigator.pop(context);
          },
          child: const Text(
            'Cancel',
            style: TextStyle(color: AppColors.mutedWarm),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: () async {
            if (isSaving) return;
            final valid = AppFormHelpers.validateAndFocusFirstInvalid(
              formKey,
              [
                (
                  node: nameFocus,
                  isInvalid: () =>
                      AppValidators.personName(
                        nameController.text,
                        label: 'Full Name',
                      ) !=
                      null,
                ),
                (
                  node: emailFocus,
                  isInvalid: () =>
                      AppValidators.email(emailController.text) != null,
                ),
                (
                  node: phoneFocus,
                  isInvalid: () =>
                      AppValidators.phMobile(
                        phoneController.text,
                        required: false,
                      ) !=
                      null,
                ),
              ],
            );
            if (!valid) return;
            isSaving = true;
            final cleanName = AppValidators.normalizePersonName(
              nameController.text,
            );
            final err = await AppData.instance.updateOwnDisplayName(cleanName);
            if (!mounted) return;
            if (err != null) {
              isSaving = false;
              AppSnackbar.showError(context, err);
              return;
            }
            setState(() {
              _adminName = cleanName;
              _adminEmail = AppValidators.normalizeEmail(emailController.text);
              final phoneNorm =
                  AppValidators.normalizePhMobile(phoneController.text);
              _adminPhone = phoneNorm.isEmpty
                  ? ''
                  : AppValidators.formatPhMobileDisplay(phoneNorm);
            });
            Navigator.pop(context);
            AppSnackbar.showSuccess(
              context,
              'Profile updated successfully.',
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Log out',
      message:
          'Are you sure you want to log out of TMDS? You will return to the sign in screen.',
      confirmLabel: 'Log out',
      icon: Icons.logout,
      isDanger: true,
    );
    if (!confirmed) return;

    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}
    AppData.instance.clearData();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppData.instance,
      builder: (context, _) {
        final theme = Theme.of(context);
        final roleLabel =
            AppData.instance.currentProfile?.role.label ?? 'Staff';
        final body = PageContainer(
          maxWidth: 600,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.pagePad),
            children: [
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundColor: AppColors.ofSoftBurgundy(context),
                      child: Icon(
                        Icons.person,
                        size: 36,
                        color: AppColors.ofMaroonAccent(context),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      _adminName,
                      style: theme.textTheme.titleLarge,
                    ),
                    if (_adminEmail.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        _adminEmail,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    if (_adminPhone.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        _adminPhone,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    FilledButton.icon(
                      onPressed: _showEditProfileDialog,
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit profile'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.ofSoftBurgundy(context),
                        foregroundColor: AppColors.ofMaroonAccent(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.business_outlined,
                        color: AppColors.ofMaroonAccent(context),
                      ),
                      title: const Text('Business'),
                      subtitle: const Text('Tony Marapao Car Detailing Services'),
                    ),
                    Divider(height: 1, color: AppColors.ofBorder(context)),
                    ListTile(
                      leading: Icon(
                        Icons.verified_user_outlined,
                        color: AppColors.ofMaroonAccent(context),
                      ),
                      title: const Text('Account type'),
                      subtitle: Text(roleLabel),
                    ),
                  ],
                ),
              ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _confirmLogout,
          icon: const Icon(Icons.logout),
          label: const Text('Log out of TMDS'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.ofSoftBurgundy(context),
            foregroundColor: AppColors.ofMaroonAccent(context),
          ),
        ),
      ],
    ),
    );

        if (widget.embedded) return body;

        return Scaffold(
          backgroundColor: AppColors.ofBackground(context),
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Back',
              icon: Icon(Icons.arrow_back, color: AppColors.ofInk(context)),
              onPressed: () => Navigator.pop(context),
            ),
            title: Text(
              'Profile',
              style: theme.textTheme.titleLarge,
            ),
            actions: [
              IconButton(
                tooltip: 'Log out',
                icon: const Icon(Icons.logout, color: AppColors.danger),
                onPressed: _confirmLogout,
              ),
            ],
          ),
          body: body,
        );
      },
    );
  }
}
