import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../services/app_data.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/form_helpers.dart';
import '../../widgets/page_container.dart';
import '../../widgets/tmds_header.dart';
import '../home/home_screen.dart';
import 'login_screen.dart';

class ForceChangePasswordScreen extends StatefulWidget {
  const ForceChangePasswordScreen({super.key});

  @override
  State<ForceChangePasswordScreen> createState() =>
      _ForceChangePasswordScreenState();
}

class _ForceChangePasswordScreenState extends State<ForceChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _newPasswordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();

  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSaving = false;

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _newPasswordFocus.dispose();
    _confirmPasswordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = Supabase.instance.client.auth.currentUser?.email ?? '';
    final valid = AppFormHelpers.validateAndFocusFirstInvalid(_formKey, [
      (
        node: _newPasswordFocus,
        isInvalid: () =>
            AppValidators.strongPassword(
              _newPasswordController.text,
              email: email,
            ) !=
            null,
      ),
      (
        node: _confirmPasswordFocus,
        isInvalid: () =>
            _confirmPasswordController.text != _newPasswordController.text,
      ),
    ]);
    if (!valid) return;

    setState(() => _isSaving = true);
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(
          password: _newPasswordController.text,
          data: const {'must_change_password': false},
        ),
      );
      if (!mounted) return;
      AppSnackbar.showSuccess(
        context,
        'Password updated. Welcome to TMDS!',
      );
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      AppSnackbar.showError(context, e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      AppSnackbar.showError(context, 'Could not update password: $e');
    }
  }

  Future<void> _signOut() async {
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
    final theme = Theme.of(context);
    final email = Supabase.instance.client.auth.currentUser?.email ?? '';
    final pwText = _newPasswordController.text;
    final strength = AppValidators.passwordStrengthScore(pwText, email: email);
    final checks = AppValidators.passwordRuleChecks(pwText, email: email);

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

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.ofBackground(context),
        body: PageContainer(
          maxWidth: 540,
          child: Column(
            children: [
              TmdsHeader(
                title: 'Change password',
                subtitle: 'Required on your first sign-in',
                trailing: IconButton(
                  tooltip: 'Log out',
                  icon: const Icon(Icons.logout_rounded, color: Colors.white),
                  onPressed: _isSaving ? null : _signOut,
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.pagePad),
                  child: AppCard(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Form(
                      key: _formKey,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Create your new password',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'You signed in with a temporary password. Set a personal password to continue.',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          const FormRequiredLegend(),
                          TextFormField(
                            controller: _newPasswordController,
                            focusNode: _newPasswordFocus,
                            obscureText: _obscureNew,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.newPassword],
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'New password *',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                tooltip: _obscureNew
                                    ? 'Show password'
                                    : 'Hide password',
                                icon: Icon(
                                  _obscureNew
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () =>
                                    setState(() => _obscureNew = !_obscureNew),
                              ),
                            ),
                            validator: (v) => AppValidators.strongPassword(
                              v,
                              email: email,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                  child: LinearProgressIndicator(
                                    value: pwText.isEmpty ? 0.0 : strength,
                                    minHeight: 6,
                                    backgroundColor: AppColors.ofBackground(
                                      context,
                                    ),
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      strengthColor,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Text(
                                strengthLabel,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: pwText.isEmpty
                                      ? AppColors.ofMuted(context)
                                      : strengthColor,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          for (final rule in checks)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Row(
                                children: [
                                  Icon(
                                    rule.passed
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    size: 16,
                                    color: rule.passed
                                        ? AppColors.success
                                        : AppColors.ofMuted(context),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      rule.label,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: rule.passed
                                                ? AppColors.ofInk(context)
                                                : AppColors.ofMuted(context),
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _confirmPasswordController,
                            focusNode: _confirmPasswordFocus,
                            obscureText: _obscureConfirm,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.newPassword],
                            onFieldSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              labelText: 'Confirm new password *',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                tooltip: _obscureConfirm
                                    ? 'Show password'
                                    : 'Hide password',
                                icon: Icon(
                                  _obscureConfirm
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () => setState(
                                  () => _obscureConfirm = !_obscureConfirm,
                                ),
                              ),
                            ),
                            validator: (v) {
                              if (v == null || v.isEmpty) {
                                return 'Please confirm your new password.';
                              }
                              if (v != _newPasswordController.text) {
                                return 'Passwords do not match.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          FilledButton(
                            onPressed: _isSaving ? null : _submit,
                            child: _isSaving
                                ? const SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Save password & continue'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
