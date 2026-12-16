import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../services/app_data.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/form_helpers.dart';
import '../../widgets/page_container.dart';
import '../../widgets/tmds_header.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({this.initialEmail = '', super.key});

  final String initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  static const int _codeLength = 6;
  static const int _resendCooldownSeconds = 60;
  static const int _maxWrongAttempts = 5;
  static const Duration _lockoutDuration = Duration(minutes: 5);
  static const String _genericSentMessage =
      'If this email is registered, a code was sent.';

  int _step = 0; // 0 = email, 1 = 6-digit code, 2 = new password
  bool _isLoading = false;
  bool _isResending = false;
  String? _infoMessage;
  String? _errorMessage;

  // Step 1: Email
  final _emailFormKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  final _emailFocus = FocusNode();
  String _email = '';

  // Step 2: 6-digit OTP
  late final List<TextEditingController> _digitControllers;
  late final List<FocusNode> _digitFocusNodes;
  late final List<FocusNode> _keyListenerFocusNodes;
  int _resendSecondsLeft = 0;
  int _failedAttempts = 0;
  DateTime? _lockedUntil;
  Timer? _ticker;

  // Step 3: New password
  final _passwordFormKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _newPasswordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail.trim());
    _digitControllers = List.generate(
      _codeLength,
      (_) => TextEditingController(),
    );
    _digitFocusNodes = List.generate(_codeLength, (_) => FocusNode());
    _keyListenerFocusNodes = List.generate(
      _codeLength,
      (_) => FocusNode(skipTraversal: true),
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _emailController.dispose();
    _emailFocus.dispose();
    for (final c in _digitControllers) {
      c.dispose();
    }
    for (final f in _digitFocusNodes) {
      f.dispose();
    }
    for (final f in _keyListenerFocusNodes) {
      f.dispose();
    }
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _newPasswordFocus.dispose();
    _confirmPasswordFocus.dispose();
    super.dispose();
  }

  void _ensureTickerRunning() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        _ticker?.cancel();
        return;
      }
      final stillCoolingDown = _resendSecondsLeft > 0;
      final stillLocked = _isLockedOut;
      if (!stillCoolingDown && !stillLocked) {
        _ticker?.cancel();
        return;
      }
      setState(() {
        if (_resendSecondsLeft > 0) {
          _resendSecondsLeft--;
        }
        if (_lockedUntil != null && !DateTime.now().isBefore(_lockedUntil!)) {
          _lockedUntil = null;
          _failedAttempts = 0;
          _errorMessage = null;
        }
      });
    });
  }

  void _startResendCooldown() {
    _resendSecondsLeft = _resendCooldownSeconds;
    _ensureTickerRunning();
  }

  bool get _isLockedOut =>
      _lockedUntil != null && DateTime.now().isBefore(_lockedUntil!);

  String get _lockoutRemainingLabel {
    if (!_isLockedOut) return '0:00';
    final secs = _lockedUntil!.difference(DateTime.now()).inSeconds.clamp(
      0,
      9999,
    );
    final m = secs ~/ 60;
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String get _currentCode =>
      _digitControllers.map((c) => c.text.trim()).join();

  void _clearDigits() {
    for (final c in _digitControllers) {
      c.clear();
    }
  }

  void _handleDigitChanged(int index, String raw) {
    final digitsOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');

    if (digitsOnly.length > 1) {
      // Handle pasting full or partial code into any box
      final toApply = digitsOnly.length >= _codeLength
          ? digitsOnly.substring(0, _codeLength)
          : digitsOnly;
      final startIdx = digitsOnly.length >= _codeLength ? 0 : index;
      for (int i = 0; i < toApply.length && (startIdx + i) < _codeLength; i++) {
        _digitControllers[startIdx + i].text = toApply[i];
        _digitControllers[startIdx + i].selection = const TextSelection.collapsed(
          offset: 1,
        );
      }
      final nextIdx = (startIdx + toApply.length).clamp(0, _codeLength - 1);
      _digitFocusNodes[nextIdx].requestFocus();
      setState(() => _errorMessage = null);
      return;
    }

    if (digitsOnly.isEmpty) {
      _digitControllers[index].text = '';
      setState(() => _errorMessage = null);
      return;
    }

    _digitControllers[index].text = digitsOnly;
    _digitControllers[index].selection = const TextSelection.collapsed(
      offset: 1,
    );
    if (index + 1 < _codeLength) {
      _digitFocusNodes[index + 1].requestFocus();
    } else {
      _digitFocusNodes[index].unfocus();
    }
    setState(() => _errorMessage = null);
  }

  Future<void> _sendCode() async {
    final valid = AppFormHelpers.validateAndFocusFirstInvalid(_emailFormKey, [
      (
        node: _emailFocus,
        isInvalid: () => AppValidators.email(_emailController.text) != null,
      ),
    ]);
    if (!valid) return;

    final normalizedEmail = AppValidators.normalizeEmail(_emailController.text);
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        normalizedEmail,
      );
      if (!mounted) return;
      _email = normalizedEmail;
      _clearDigits();
      _startResendCooldown();
      setState(() {
        _step = 1;
        _infoMessage = _genericSentMessage;
        _errorMessage = null;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      final msg = e.message.toLowerCase();
      if (msg.contains('rate') || msg.contains('too many') || e.statusCode == '429') {
        setState(() {
          _errorMessage =
              'Too many requests. Please wait a minute before trying again.';
        });
      } else {
        // Do not reveal whether the email is registered
        _email = normalizedEmail;
        _clearDigits();
        _startResendCooldown();
        setState(() {
          _step = 1;
          _infoMessage = _genericSentMessage;
          _errorMessage = null;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Could not send the code. Check your internet connection and try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _resendCode() async {
    if (_isResending || _resendSecondsLeft > 0 || _email.isEmpty) return;
    setState(() {
      _isResending = true;
      _errorMessage = null;
    });

    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(_email);
      if (!mounted) return;
      _startResendCooldown();
      setState(() {
        _infoMessage = _genericSentMessage;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      final msg = e.message.toLowerCase();
      if (msg.contains('rate') || msg.contains('too many') || e.statusCode == '429') {
        setState(() {
          _errorMessage =
              'Please wait a moment before requesting another code.';
        });
      } else {
        _startResendCooldown();
        setState(() {
          _infoMessage = _genericSentMessage;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Could not resend the code. Check your internet connection and try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _isResending = false);
      }
    }
  }

  Future<void> _verifyCode() async {
    if (_isLockedOut) return;
    final code = _currentCode;
    if (code.length != _codeLength) {
      setState(() {
        _errorMessage = 'Enter the 6-digit code sent to your email.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.recovery,
        email: _email,
        token: code,
      );

      // Block deactivated users immediately using the same active check as login
      await AppData.instance.refreshCurrentProfile(notify: false);
      final profile = AppData.instance.currentProfile;
      if (profile == null || !profile.active) {
        try {
          await Supabase.instance.client.auth.signOut();
        } catch (_) {}
        AppData.instance.clearData();
        _clearDigits();
        if (!mounted) return;
        AppSnackbar.showError(
          context,
          'Your account is not active. Ask your admin for access.',
        );
        Navigator.pop(context, false);
        return;
      }

      _clearDigits();
      _failedAttempts = 0;
      _lockedUntil = null;
      if (!mounted) return;
      setState(() {
        _step = 2;
        _errorMessage = null;
      });
    } on AuthException {
      if (!mounted) return;
      _failedAttempts++;
      if (_failedAttempts >= _maxWrongAttempts) {
        _lockedUntil = DateTime.now().add(_lockoutDuration);
        _ensureTickerRunning();
        setState(() {
          _errorMessage =
              'Too many wrong attempts. Try again in $_lockoutRemainingLabel.';
        });
      } else {
        final remaining = _maxWrongAttempts - _failedAttempts;
        setState(() {
          _errorMessage =
              'Invalid or expired code. $remaining ${remaining == 1 ? 'attempt' : 'attempts'} left.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Could not verify the code. Check your internet connection and try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveNewPassword() async {
    final valid = AppFormHelpers.validateAndFocusFirstInvalid(
      _passwordFormKey,
      [
        (
          node: _newPasswordFocus,
          isInvalid: () =>
              AppValidators.strongPassword(
                _newPasswordController.text,
                email: _email,
              ) !=
              null,
        ),
        (
          node: _confirmPasswordFocus,
          isInvalid: () =>
              _confirmPasswordController.text != _newPasswordController.text,
        ),
      ],
    );
    if (!valid) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Re-verify account is still active before allowing password update
      await AppData.instance.refreshCurrentProfile(notify: false);
      final profile = AppData.instance.currentProfile;
      if (profile == null || !profile.active) {
        try {
          await Supabase.instance.client.auth.signOut();
        } catch (_) {}
        AppData.instance.clearData();
        if (!mounted) return;
        AppSnackbar.showError(
          context,
          'Your account is not active. Ask your admin for access.',
        );
        Navigator.pop(context, false);
        return;
      }

      final currentMeta =
          Supabase.instance.client.auth.currentUser?.userMetadata;
      final hasMustChangeFlag =
          currentMeta != null &&
          currentMeta.containsKey('must_change_password');

      await Supabase.instance.client.auth.updateUser(
        UserAttributes(
          password: _newPasswordController.text,
          data: hasMustChangeFlag
              ? const {'must_change_password': false}
              : null,
        ),
      );

      // Sign out the recovery session so the user signs in fresh
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
      AppData.instance.clearData();

      if (!mounted) return;
      Navigator.pop(context, true);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message.isNotEmpty
            ? e.message
            : 'Could not update your password. Please try again.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Could not update your password. Check your connection and try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleBack() async {
    if (_isLoading) return;
    if (_step == 2) {
      // Clean up recovery session if user cancels before finishing
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
      AppData.instance.clearData();
      if (!mounted) return;
      Navigator.pop(context, false);
      return;
    }
    if (_step == 1) {
      setState(() {
        _step = 0;
        _errorMessage = null;
      });
      return;
    }
    Navigator.pop(context, false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stepSubtitle = switch (_step) {
      0 => 'Step 1 of 3 • Enter your email',
      1 => 'Step 2 of 3 • Enter 6-digit code',
      _ => 'Step 3 of 3 • Set a new password',
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBack();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.ofBackground(context),
        body: PageContainer(
          maxWidth: 540,
          child: Column(
            children: [
              TmdsHeader(
                title: 'Forgot password',
                subtitle: stepSubtitle,
                showBack: true,
                onBack: _handleBack,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.pagePad),
                  child: AppCard(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: switch (_step) {
                      0 => _buildEmailStep(theme),
                      1 => _buildCodeStep(theme),
                      _ => _buildNewPasswordStep(theme),
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmailStep(ThemeData theme) {
    return Form(
      key: _emailFormKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Reset with a 6-digit code', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Enter your account email and we will send a 6-digit verification code.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          const FormRequiredLegend(),
          TextFormField(
            controller: _emailController,
            focusNode: _emailFocus,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            onFieldSubmitted: (_) => _sendCode(),
            decoration: const InputDecoration(
              labelText: 'Email address *',
              hintText: 'e.g. staff@tmds.com',
              prefixIcon: Icon(Icons.email_outlined),
            ),
            validator: AppValidators.email,
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: AppSpacing.md),
            _ErrorBanner(message: _errorMessage!),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: _isLoading ? null : _sendCode,
            child: _isLoading
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Send code'),
          ),
        ],
      ),
    );
  }

  Widget _buildCodeStep(ThemeData theme) {
    final locked = _isLockedOut;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Check your email', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(
          _infoMessage ?? _genericSentMessage,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: AppColors.ofInk(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Enter the 6-digit code for $_email (you can also paste it).',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: List.generate(_codeLength, (i) {
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  left: i == 0 ? 0 : 4,
                  right: i == _codeLength - 1 ? 0 : 4,
                ),
                child: KeyboardListener(
                  focusNode: _keyListenerFocusNodes[i],
                  onKeyEvent: (event) {
                    if (event is KeyDownEvent &&
                        event.logicalKey == LogicalKeyboardKey.backspace &&
                        _digitControllers[i].text.isEmpty &&
                        i > 0) {
                      _digitControllers[i - 1].clear();
                      _digitFocusNodes[i - 1].requestFocus();
                    }
                  },
                  child: TextField(
                    controller: _digitControllers[i],
                    focusNode: _digitFocusNodes[i],
                    enabled: !locked && !_isLoading,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    textInputAction: i == _codeLength - 1
                        ? TextInputAction.done
                        : TextInputAction.next,
                    enableSuggestions: false,
                    autocorrect: false,
                    autofillHints: null,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      counterText: '',
                      contentPadding: EdgeInsets.symmetric(vertical: 14),
                    ),
                    onChanged: (val) => _handleDigitChanged(i, val),
                    onSubmitted: (_) {
                      if (i == _codeLength - 1 && !locked && !_isLoading) {
                        _verifyCode();
                      }
                    },
                  ),
                ),
              ),
            );
          }),
        ),
        if (locked) ...[
          const SizedBox(height: AppSpacing.md),
          _ErrorBanner(
            message:
                'Too many wrong attempts. Try again in $_lockoutRemainingLabel.',
          ),
        ] else if (_errorMessage != null) ...[
          const SizedBox(height: AppSpacing.md),
          _ErrorBanner(message: _errorMessage!),
        ],
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          onPressed: (locked || _isLoading) ? null : _verifyCode,
          child: _isLoading
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Verify code'),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _isLoading
                  ? null
                  : () => setState(() {
                      _step = 0;
                      _errorMessage = null;
                    }),
              child: const Text('Change email'),
            ),
            TextButton(
              onPressed: (_resendSecondsLeft > 0 || _isResending || _isLoading)
                  ? null
                  : _resendCode,
              child: Text(
                _isResending
                    ? 'Sending...'
                    : (_resendSecondsLeft > 0
                          ? 'Resend code (${_resendSecondsLeft}s)'
                          : 'Resend code'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNewPasswordStep(ThemeData theme) {
    final pwText = _newPasswordController.text;
    final strength = AppValidators.passwordStrengthScore(pwText, email: _email);
    final checks = AppValidators.passwordRuleChecks(pwText, email: _email);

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

    return Form(
      key: _passwordFormKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Create your new password', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Choose a strong password for $_email.',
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
                tooltip: _obscureNew ? 'Show password' : 'Hide password',
                icon: Icon(
                  _obscureNew
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => _obscureNew = !_obscureNew),
              ),
            ),
            validator: (v) => AppValidators.strongPassword(v, email: _email),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: LinearProgressIndicator(
                    value: pwText.isEmpty ? 0.0 : strength,
                    minHeight: 6,
                    backgroundColor: AppColors.ofBackground(context),
                    valueColor: AlwaysStoppedAnimation<Color>(strengthColor),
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
                      style: theme.textTheme.bodySmall?.copyWith(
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
            onFieldSubmitted: (_) => _saveNewPassword(),
            decoration: InputDecoration(
              labelText: 'Confirm new password *',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: _obscureConfirm ? 'Show password' : 'Hide password',
                icon: Icon(
                  _obscureConfirm
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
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
          if (_errorMessage != null) ...[
            const SizedBox(height: AppSpacing.md),
            _ErrorBanner(message: _errorMessage!),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: _isLoading ? null : _saveNewPassword,
            child: _isLoading
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Save new password'),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.error_outline, size: 18, color: AppColors.danger),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            message,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.danger),
          ),
        ),
      ],
    );
  }
}
