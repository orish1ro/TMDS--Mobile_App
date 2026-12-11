import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/text_scale_controller.dart';
import '../../core/theme/theme_mode_controller.dart';
import '../../core/utils/validators.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/form_helpers.dart';
import '../../widgets/page_container.dart';
import '../auth/login_screen.dart';
import '../help/help_screen.dart';
import '../module/module_screen.dart';
import '../../models/user_profile.dart';
import '../../services/app_data.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {

  // ── Delete all archives ───────────────────────────────
  Future<void> _confirmDeleteAllArchives() async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete all archives?',
      message:
          'This will permanently delete ALL archived records. This action cannot be undone.',
      confirmLabel: 'Delete',
      icon: Icons.delete_forever,
      isDanger: true,
    );
    if (!confirmed) return;

    final err = await AppData.instance.deleteAllArchives();
    if (!mounted) return;
    if (err != null) {
      AppSnackbar.showError(context, err);
      return;
    }
    AppSnackbar.showError(context, 'All archived records deleted.');
  }

  // ── Logout ──────────────────────────────────────────────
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

  // ── Change Password ──────────────────────────────────────
  void _openChangePasswordDialog() {
    final formKey              = GlobalKey<FormState>();
    final currentPwController  = TextEditingController();
    final newPwController      = TextEditingController();
    final confirmPwController  = TextEditingController();
    final currentFocus         = FocusNode();
    final newFocus             = FocusNode();
    final confirmFocus         = FocusNode();
    final userEmail = Supabase.instance.client.auth.currentUser?.email ?? '';
    bool obscureCurrent  = true;
    bool obscureNew      = true;
    bool obscureConfirm  = true;
    bool isLoading       = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final pwText = newPwController.text;
          final strength = AppValidators.passwordStrengthScore(
            pwText,
            email: userEmail,
          );
          final checks = AppValidators.passwordRuleChecks(
            pwText,
            email: userEmail,
          );
          final Color strengthColor;
          final String strengthLabel;
          if (pwText.isEmpty) {
            strengthColor = AppColors.border;
            strengthLabel = 'Enter a strong password';
          } else if (strength < 0.45) {
            strengthColor = AppColors.danger;
            strengthLabel = 'Weak';
          } else if (strength < 0.85) {
            strengthColor = AppColors.warning;
            strengthLabel = 'Fair';
          } else {
            strengthColor = AppColors.success;
            strengthLabel = 'Strong';
          }

          return AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.r28),
            ),
            title: Row(
              children: [
                const Icon(Icons.lock_reset, color: AppColors.burgundy, size: 22),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Change password',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Enter your current password, then your new password below.',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    const FormRequiredLegend(),

                    // Current password
                    TextFormField(
                      controller: currentPwController,
                      focusNode: currentFocus,
                      obscureText: obscureCurrent,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.password],
                      decoration: InputDecoration(
                        labelText: 'Current Password *',
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: obscureCurrent ? 'Show password' : 'Hide password',
                          icon: Icon(obscureCurrent
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                          onPressed: () =>
                              setModal(() => obscureCurrent = !obscureCurrent),
                        ),
                      ),
                      validator: AppValidators.loginPassword,
                    ),
                    const SizedBox(height: 12),

                    // New password
                    TextFormField(
                      controller: newPwController,
                      focusNode: newFocus,
                      obscureText: obscureNew,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.newPassword],
                      onChanged: (_) => setModal(() {}),
                      decoration: InputDecoration(
                        labelText: 'New Password *',
                        prefixIcon: const Icon(Icons.lock_open_outlined),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: obscureNew ? 'Show password' : 'Hide password',
                          icon: Icon(obscureNew
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                          onPressed: () =>
                              setModal(() => obscureNew = !obscureNew),
                        ),
                      ),
                      validator: (v) =>
                          AppValidators.newPasswordDifferentFromCurrent(
                            v,
                            currentPwController.text,
                            email: userEmail,
                          ),
                    ),
                    const SizedBox(height: 8),

                    // Live strength bar + rule checklist
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            child: LinearProgressIndicator(
                              value: pwText.isEmpty ? 0.0 : strength,
                              minHeight: 6,
                              backgroundColor: AppColors.background,
                              valueColor: AlwaysStoppedAnimation<Color>(strengthColor),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          strengthLabel,
                          style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: pwText.isEmpty ? AppColors.mutedWarm : strengthColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final rule in checks)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(
                          children: [
                            Icon(
                              rule.passed
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 14,
                              color: rule.passed ? AppColors.success : AppColors.muted,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                rule.label,
                                style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                                  color: rule.passed
                                      ? AppColors.inkWarm
                                      : AppColors.mutedWarm,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 10),

                    // Confirm new password
                    TextFormField(
                      controller: confirmPwController,
                      focusNode: confirmFocus,
                      obscureText: obscureConfirm,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: 'Confirm New Password *',
                        prefixIcon: const Icon(Icons.lock_outlined),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: obscureConfirm ? 'Show password' : 'Hide password',
                          icon: Icon(obscureConfirm
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                          onPressed: () =>
                              setModal(() => obscureConfirm = !obscureConfirm),
                        ),
                      ),
                      validator: (v) => AppValidators.confirmPassword(
                        v,
                        newPwController.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isLoading ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel', style: TextStyle(color: AppColors.muted)),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.burgundy,
                  foregroundColor: Colors.white,
                ),
                onPressed: isLoading
                    ? null
                    : () async {
                        final valid =
                            AppFormHelpers.validateAndFocusFirstInvalid(
                              formKey,
                              [
                                (
                                  node: currentFocus,
                                  isInvalid: () =>
                                      AppValidators.loginPassword(
                                        currentPwController.text,
                                      ) !=
                                      null,
                                ),
                                (
                                  node: newFocus,
                                  isInvalid: () =>
                                      AppValidators
                                          .newPasswordDifferentFromCurrent(
                                            newPwController.text,
                                            currentPwController.text,
                                            email: userEmail,
                                          ) !=
                                      null,
                                ),
                                (
                                  node: confirmFocus,
                                  isInvalid: () =>
                                      AppValidators.confirmPassword(
                                        confirmPwController.text,
                                        newPwController.text,
                                      ) !=
                                      null,
                                ),
                              ],
                            );
                        if (!valid) return;
                        final current = currentPwController.text.trim();
                        final newPw   = newPwController.text.trim();

                        setModal(() => isLoading = true);

                        try {
                          // Re-authenticate to verify current password
                          await Supabase.instance.client.auth.signInWithPassword(
                            email: userEmail,
                            password: current,
                          );

                          // Update to new password
                          await Supabase.instance.client.auth.updateUser(
                            UserAttributes(password: newPw),
                          );

                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          if (!mounted) return;
                          AppSnackbar.showSuccess(
                            context,
                            'Password changed successfully.',
                          );
                        } catch (e) {
                          setModal(() => isLoading = false);
                          String msg = e.toString();
                          if (msg.contains('Invalid login credentials') ||
                              msg.contains('invalid_credentials')) {
                            msg = 'Current password is incorrect. Please try again.';
                          }
                          if (mounted) {
                            AppSnackbar.showError(context, 'Error: $msg');
                          }
                        }
                      },
                child: isLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Change password'),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
    backgroundColor: AppColors.ofBackground(context),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      leading: (!isWide && Navigator.canPop(context))
          ? IconButton(
              icon: Icon(Icons.arrow_back, color: AppColors.ofInk(context)),
              tooltip: 'Back',
              onPressed: () => Navigator.pop(context),
            )
          : null,
      title: Text(
        'Settings',
        style: Theme.of(context).textTheme.titleLarge,
      ),
    ),
    body: PageContainer(
      maxWidth: 600,
      child: ListView(
        padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Make it yours.',
          style: Theme.of(context).textTheme.displayMedium,
        ),
        const SizedBox(height: 14),

        // ── Appearance (Light / Dark / System) ───────────
        _sectionLabel('Appearance'),
        const SizedBox(height: 8),
        AppCard(
          child: ValueListenableBuilder<ThemeMode>(
            valueListenable: ThemeModeController.instance.mode,
            builder: (context, currentMode, _) {
              final theme = Theme.of(context);
              const options = [
                (mode: ThemeMode.light, label: 'Light', icon: Icons.light_mode_outlined),
                (mode: ThemeMode.dark, label: 'Dark', icon: Icons.dark_mode_outlined),
                (mode: ThemeMode.system, label: 'System', icon: Icons.brightness_auto_outlined),
              ];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Theme mode', style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Choose Light, Dark, or match your device setting.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      for (int i = 0; i < options.length; i++) ...[
                        if (i > 0) const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: () {
                            final opt = options[i];
                            final selected = opt.mode == currentMode;
                            return Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () => ThemeModeController.instance
                                    .setMode(opt.mode),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.r12,
                                ),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  constraints: const BoxConstraints(
                                    minHeight: 52,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.xs,
                                    vertical: AppSpacing.sm,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? AppColors.burgundy
                                        : AppColors.ofField(context),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.r12,
                                    ),
                                    border: Border.all(
                                      color: selected
                                          ? AppColors.burgundy
                                          : AppColors.ofBorder(context),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        opt.icon,
                                        size: 18,
                                        color: selected
                                            ? Colors.white
                                            : AppColors.ofMaroonAccent(context),
                                      ),
                                      const SizedBox(height: 2),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          opt.label,
                                          maxLines: 1,
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                color: selected
                                                    ? Colors.white
                                                    : AppColors.ofInk(context),
                                                fontWeight: selected
                                                    ? FontWeight.w700
                                                    : FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }(),
                        ),
                      ],
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 18),

        // ── Display / Text size ───────────────────────────
        _sectionLabel('Display'),
        const SizedBox(height: 8),
        AppCard(
          child: ValueListenableBuilder<TextSizeOption>(
            valueListenable: TextScaleController.instance.option,
            builder: (context, currentOption, _) {
              final theme = Theme.of(context);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Text size', style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Makes words and numbers easier to read across the app.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: TextSizeOption.values.map((opt) {
                      final selected = opt == currentOption;
                      return selected
                          ? FilledButton(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 56),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                ),
                              ),
                              onPressed: () =>
                                  TextScaleController.instance.setOption(opt),
                              child: Text(opt.label),
                            )
                          : OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.ofInk(context),
                                side: BorderSide(
                                  color: AppColors.ofBorder(context),
                                ),
                                minimumSize: const Size(0, 56),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                ),
                              ),
                              onPressed: () =>
                                  TextScaleController.instance.setOption(opt),
                              child: Text(opt.label),
                            );
                    }).toList(),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 18),

        // ── Data & Records ────────────────────────────────
        _sectionLabel('Data & Records'),
        const SizedBox(height: 8),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              if (AppData.instance.canView(AppModuleKey.archives))
                ListTile(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ModuleScreen(
                          module: AppModule.customers,
                          initialFilter: 'Archived',
                        ),
                      ),
                    );
                  },
                  leading: const Icon(
                    Icons.archive_outlined,
                    color: AppColors.burgundy,
                  ),
                  title: const Text('View Archives'),
                  subtitle: const Text(
                    'Access completed and auto-archived records',
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    color: AppColors.mutedWarm,
                  ),
                ),
              if (AppData.instance.canView(AppModuleKey.archives) &&
                  AppData.instance.canEdit(AppModuleKey.archives))
                const Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: AppColors.border,
                ),
              if (AppData.instance.canEdit(AppModuleKey.archives))
                ListTile(
                  onTap: _confirmDeleteAllArchives,
                  leading: const Icon(
                    Icons.delete_forever,
                    color: AppColors.danger,
                  ),
                  title: const Text(
                    'Delete Archives',
                    style: TextStyle(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text('Permanently remove all archived records'),
                  trailing: const Icon(
                    Icons.chevron_right,
                    color: AppColors.danger,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // ── Account ───────────────────────────────────────
        _sectionLabel('Account'),
        const SizedBox(height: 8),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                onTap: _openChangePasswordDialog,
                leading: const Icon(
                  Icons.lock_reset,
                  color: AppColors.burgundy,
                ),
                title: const Text(
                  'Change Password',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Update your admin account password'),
                trailing: const Icon(Icons.chevron_right, color: AppColors.mutedWarm),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.border),
              ListTile(
                onTap: _confirmLogout,
                leading: const Icon(Icons.logout, color: AppColors.danger),
                title: const Text(
                  'Log out',
                  style: TextStyle(
                    color: AppColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: const Text('Sign out of your TMDS session'),
                trailing: const Icon(Icons.chevron_right, color: AppColors.danger),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // ── About ─────────────────────────────────────────
        _sectionLabel('About'),
        const SizedBox(height: 8),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const HelpScreen(),
                    ),
                  );
                },
                leading: const Icon(
                  Icons.help_outline_rounded,
                  color: AppColors.burgundy,
                ),
                title: const Text(
                  'Help & User Guide',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Getting started, user guide, and FAQ'),
                trailing: const Icon(
                  Icons.chevron_right,
                  color: AppColors.mutedWarm,
                ),
              ),
              const Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: AppColors.border,
              ),
              const ListTile(
                leading: Icon(Icons.info_outline, color: AppColors.burgundy),
                title: Text('About TMDS'),
                subtitle: Text(
                  'Tony Marapao Car Detailing Management System\nVersion 1.0.0',
                ),
              ),
            ],
          ),
        ),
      ],
    ),
    ),
  );
  }

  Widget _sectionLabel(String label) => Builder(
    builder: (context) => Text(
      label.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
      ),
    ),
  );
}
