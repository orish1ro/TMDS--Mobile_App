import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../services/app_data.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/page_container.dart';
import '../../widgets/tmds_logo.dart';
import '../home/home_screen.dart';
import 'force_change_password_screen.dart';
import 'forgot_password_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final formKey = GlobalKey<FormState>();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  bool obscurePassword = true;
  bool loading = false;
  bool rememberMe = true;
  bool _showSignInForm = false;

  @override
  void initState() {
    super.initState();
    _loadRememberFlag();
  }

  /// Only load the "remember me" flag and saved email.
  /// We do NOT pre-fill the password field so the OS can offer
  /// its own autofill/save-password suggestion naturally.
  Future<void> _loadRememberFlag() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedRemember = prefs.getBool('remember_credentials') ?? true;
      final savedEmail = prefs.getString('saved_email') ?? '';

      if (mounted) {
        setState(() {
          rememberMe = savedRemember;
          if (savedRemember && savedEmail.isNotEmpty) {
            emailController.text = savedEmail;
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _saveCredentials() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('remember_credentials', rememberMe);
      if (rememberMe) {
        await prefs.setString('saved_email', emailController.text.trim());
      } else {
        await prefs.remove('saved_email');
        await prefs.remove('saved_password');
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> signIn() async {
    if (!formKey.currentState!.validate()) return;

    TextInput.finishAutofillContext(shouldSave: rememberMe);

    setState(() => loading = true);
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: AppValidators.normalizeEmail(emailController.text),
        password: passwordController.text,
      );

      await _saveCredentials();
      await AppData.instance.initializeFromSupabase();

      final profile = AppData.instance.currentProfile;
      if (profile == null || !profile.active) {
        await Supabase.instance.client.auth.signOut();
        AppData.instance.clearData();
        if (mounted) {
          setState(() => loading = false);
          AppSnackbar.showError(
            context,
            'Your account is not active. Ask your admin for access.',
          );
        }
        return;
      }

      if (!mounted) return;
      final mustChangePassword =
          Supabase.instance.client.auth.currentUser
              ?.userMetadata?['must_change_password'] ==
          true;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => mustChangePassword
              ? const ForceChangePasswordScreen()
              : const HomeScreen(),
        ),
      );
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => loading = false);
        AppSnackbar.showError(context, e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => loading = false);
        AppSnackbar.showError(context, 'Login error: $e');
      }
    }
  }

  Future<void> _openForgotPasswordDialog() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ForgotPasswordScreen(
          initialEmail: emailController.text.trim(),
        ),
      ),
    );
    if (changed == true && mounted) {
      passwordController.clear();
      AppSnackbar.showSuccess(context, 'Password changed, please log in');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor:
          _showSignInForm ? AppColors.burgundy : AppColors.cream,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: _showSignInForm ? _buildFormSection() : _buildWelcomeSection(),
      ),
    );
  }

  Widget _buildWelcomeSection() {
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('welcome'),
      color: AppColors.cream,
      child: Stack(
        children: [
          // Top-left burgundy curve
          Positioned(
            top: -80,
            left: -80,
            child: Container(
              width: 280,
              height: 280,
              decoration: const BoxDecoration(
                color: AppColors.burgundy,
                shape: BoxShape.circle,
              ),
            ),
          ),
          // Small dark accent dot
          Positioned(
            top: 64,
            right: 96,
            child: Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: AppColors.inkWarm,
                shape: BoxShape.circle,
              ),
            ),
          ),
          // Right amber orb
          Positioned(
            top: 120,
            right: -90,
            child: Container(
              width: 170,
              height: 170,
              decoration: const BoxDecoration(
                color: AppColors.amberOrb,
                shape: BoxShape.circle,
              ),
            ),
          ),
          // Bottom burgundy arch with logo
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xxl,
                AppSpacing.xxl,
                AppSpacing.xxl,
                AppSpacing.xxl,
              ),
              decoration: const BoxDecoration(
                color: AppColors.burgundy,
                borderRadius: BorderRadius.vertical(
                  top: Radius.elliptical(260, 72),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const TmdsLogo(size: 120),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Tony Marapao\nCar Detailing Services',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Center hero copy & Sign In button
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 150, 28, 220),
                child: PageContainer(
                  maxWidth: 420,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Detail\nthe day.',
                        style: theme.textTheme.displayLarge?.copyWith(
                          height: 1.05,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Manage bookings, payments and your crew in one place.',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: AppColors.mutedWarm,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      FilledButton(
                        onPressed: () => setState(() => _showSignInForm = true),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.inkWarm,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Sign In'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Top-left TMDS brand label
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Text(
                'TMDS',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormSection() {
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('form'),
      color: AppColors.burgundy,
      child: Column(
        children: [
          // Top cream arch with logo & back button
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: AppColors.cream,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.elliptical(260, 72),
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        tooltip: 'Back to welcome',
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: AppColors.inkWarm,
                        ),
                        onPressed: () =>
                            setState(() => _showSignInForm = false),
                      ),
                    ),
                    const TmdsLogo(size: 96),
                  ],
                ),
              ),
            ),
          ),
          // Burgundy form body
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: PageContainer(
                  maxWidth: 420,
                  child: AutofillGroup(
                    child: Form(
                      key: formKey,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Ready to roll?',
                            style: theme.textTheme.displayMedium?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Sign in to manage your detailing operations.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xxl),
                          TextFormField(
                            controller: emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            style: const TextStyle(color: Colors.white),
                            autofillHints: const [
                              AutofillHints.email,
                              AutofillHints.username,
                            ],
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: AppColors.burgundyInputFill,
                              labelText: 'Email address *',
                              labelStyle: const TextStyle(color: Colors.white70),
                              prefixIcon: const Icon(
                                Icons.email_outlined,
                                color: Colors.white70,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.r16,
                                ),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.r16,
                                ),
                                borderSide: const BorderSide(
                                  color: Colors.white,
                                  width: 1.5,
                                ),
                              ),
                            ),
                            validator: AppValidators.email,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          TextFormField(
                            controller: passwordController,
                            obscureText: obscurePassword,
                            textInputAction: TextInputAction.done,
                            style: const TextStyle(color: Colors.white),
                            onFieldSubmitted: (_) => loading ? null : signIn(),
                            autofillHints: const [AutofillHints.password],
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: AppColors.burgundyInputFill,
                              labelText: 'Password *',
                              labelStyle: const TextStyle(color: Colors.white70),
                              prefixIcon: const Icon(
                                Icons.lock_outline,
                                color: Colors.white70,
                              ),
                              suffixIcon: IconButton(
                                tooltip: obscurePassword
                                    ? 'Show password'
                                    : 'Hide password',
                                onPressed: () => setState(
                                  () => obscurePassword = !obscurePassword,
                                ),
                                icon: Icon(
                                  obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: Colors.white70,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.r16,
                                ),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.r16,
                                ),
                                borderSide: const BorderSide(
                                  color: Colors.white,
                                  width: 1.5,
                                ),
                              ),
                            ),
                            validator: AppValidators.loginPassword,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              InkWell(
                                onTap: () =>
                                    setState(() => rememberMe = !rememberMe),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.r12,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        height: 24,
                                        width: 24,
                                        child: Checkbox(
                                          value: rememberMe,
                                          checkColor: AppColors.burgundy,
                                          fillColor:
                                              WidgetStateProperty.all(
                                                Colors.white,
                                              ),
                                          onChanged: (val) {
                                            setState(
                                              () => rememberMe = val ?? false,
                                            );
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Text(
                                        'Save & Autofill',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(color: Colors.white),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: _openForgotPasswordDialog,
                                child: Text(
                                  'Forgot password?',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          FilledButton.icon(
                            onPressed: loading ? null : signIn,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.cream,
                              foregroundColor: AppColors.inkWarm,
                            ),
                            icon: loading
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.inkWarm,
                                    ),
                                  )
                                : const Icon(Icons.login),
                            label: Text(loading ? 'Signing in...' : 'Sign In'),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Text(
                            'Official TMDS Car Detailing System',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
