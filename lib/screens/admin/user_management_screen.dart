import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../models/user_profile.dart';
import '../../services/app_data.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_search_bar.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/form_helpers.dart';
import '../../widgets/page_container.dart';
import '../../widgets/skeleton_card.dart';
import '../../widgets/status_badge.dart';

class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<UserProfile> _users = [];
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final list = await AppData.instance.listProfiles();
      if (!mounted) return;
      setState(() {
        _users = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.toString();
      });
    }
  }

  void _openUserSheet({UserProfile? existing}) {
    final isEditing = existing != null;
    final isSelf = existing?.id == AppData.instance.currentProfile?.id;

    final formKey = GlobalKey<FormState>();
    final emailController = TextEditingController(text: existing?.email ?? '');
    final passwordController = TextEditingController();
    final nameController = TextEditingController(
      text: existing?.displayName ?? '',
    );

    final emailFocus = FocusNode();
    final passwordFocus = FocusNode();
    final nameFocus = FocusNode();

    UserRole role = existing?.role ?? UserRole.staff;
    bool active = existing?.active ?? true;
    bool obscurePassword = true;
    bool isSaving = false;
    String? submitError;

    final Map<AppModuleKey, AccessLevel> permissions = {
      for (final mod in AppModuleKey.values)
        mod: existing?.permissions[mod] ?? AccessLevel.none,
    };

    showAppBottomSheet<void>(
      context: context,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final theme = Theme.of(ctx);
            final emailText = emailController.text.trim();
            final pwText = passwordController.text;
            final strength = AppValidators.passwordStrengthScore(
              pwText,
              email: emailText,
            );
            final checks = AppValidators.passwordRuleChecks(
              pwText,
              email: emailText,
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

            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              child: Form(
                key: formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            isEditing ? 'Edit user' : 'Add user',
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close_rounded),
                          onPressed:
                              isSaving ? null : () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    const FormRequiredLegend(),

                    if (!isEditing) ...[
                      TextFormField(
                        controller: emailController,
                        focusNode: emailFocus,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        onChanged: (_) => setSheetState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Email *',
                          hintText: 'e.g. staff@tmds.com',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: AppValidators.email,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: passwordController,
                        focusNode: passwordFocus,
                        obscureText: obscurePassword,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.newPassword],
                        onChanged: (_) => setSheetState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Password *',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: obscurePassword
                                ? 'Show password'
                                : 'Hide password',
                            icon: Icon(
                              obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setSheetState(
                              () => obscurePassword = !obscurePassword,
                            ),
                          ),
                        ),
                        validator: (v) => AppValidators.strongPassword(
                          v,
                          email: emailController.text,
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
                                backgroundColor: AppColors.background,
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
                                  ? AppColors.mutedWarm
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
                                    : AppColors.muted,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  rule.label,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: rule.passed
                                        ? AppColors.inkWarm
                                        : AppColors.mutedWarm,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: AppSpacing.md),
                    ] else ...[
                      Text(
                        existing.email,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],

                    TextFormField(
                      controller: nameController,
                      focusNode: nameFocus,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.name],
                      maxLength: 60,
                      buildCounter: AppFormHelpers.buildCounterNearLimit,
                      decoration: const InputDecoration(
                        labelText: 'Display name *',
                        hintText: 'e.g. Juan Dela Cruz',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (v) =>
                          AppValidators.personName(v, label: 'Display name'),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    Text('Role', style: theme.textTheme.titleSmall),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: _RoleChoiceButton(
                            label: 'Admin',
                            selected: role == UserRole.admin,
                            enabled: !isSelf && !isSaving,
                            onTap: () =>
                                setSheetState(() => role = UserRole.admin),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _RoleChoiceButton(
                            label: 'Staff',
                            selected: role == UserRole.staff,
                            enabled: !isSelf && !isSaving,
                            onTap: () =>
                                setSheetState(() => role = UserRole.staff),
                          ),
                        ),
                      ],
                    ),

                    if (isEditing) ...[
                      const SizedBox(height: AppSpacing.md),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Active',
                          style: theme.textTheme.titleSmall,
                        ),
                        subtitle: Text(
                          active
                              ? 'User can sign in and open allowed modules'
                              : 'User is blocked from signing in',
                          style: theme.textTheme.bodySmall,
                        ),
                        value: active,
                        activeThumbColor: AppColors.burgundy,
                        onChanged: (isSelf || isSaving)
                            ? null
                            : (val) => setSheetState(() => active = val),
                      ),
                    ],

                    if (isSelf) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'You cannot change your own role or deactivate your own account.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.warningStrongText,
                        ),
                      ),
                    ],

                    const SizedBox(height: AppSpacing.lg),

                    if (role == UserRole.admin)
                      AppCard(
                        color: AppColors.cream,
                        borderColor: Colors.transparent,
                        child: Row(
                          children: [
                            const Icon(
                              Icons.verified_user_outlined,
                              color: AppColors.burgundy,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Text(
                                'Admins can open everything.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      Text(
                        'Module permissions',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          OutlinedButton(
                            onPressed: isSaving
                                ? null
                                : () => setSheetState(() {
                                    for (final mod in AppModuleKey.values) {
                                      permissions[mod] = AccessLevel.none;
                                    }
                                  }),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                              ),
                            ),
                            child: const Text('No access'),
                          ),
                          OutlinedButton(
                            onPressed: isSaving
                                ? null
                                : () => setSheetState(() {
                                    for (final mod in AppModuleKey.values) {
                                      permissions[mod] = AccessLevel.view;
                                    }
                                  }),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                              ),
                            ),
                            child: const Text('View only'),
                          ),
                          FilledButton.tonal(
                            onPressed: isSaving
                                ? null
                                : () => setSheetState(() {
                                    for (final mod in AppModuleKey.values) {
                                      permissions[mod] = AccessLevel.edit;
                                    }
                                  }),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.softBurgundy,
                              foregroundColor: AppColors.burgundyDark,
                              minimumSize: const Size(0, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                              ),
                            ),
                            child: const Text('Full access'),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      for (final mod in AppModuleKey.values) ...[
                        AppCard(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                mod.label,
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Container(
                                padding: const EdgeInsets.all(AppSpacing.xs),
                                decoration: BoxDecoration(
                                  color: AppColors.inputFill,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.r20,
                                  ),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  children: [
                                    for (final lvl in AccessLevel.values) ...[
                                      if (lvl != AccessLevel.none)
                                        const SizedBox(width: AppSpacing.xs),
                                      Expanded(
                                        child: _LevelChip(
                                          label: lvl.label,
                                          selected: permissions[mod] == lvl,
                                          onTap: isSaving
                                              ? null
                                              : () => setSheetState(
                                                  () => permissions[mod] = lvl,
                                                ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],

                    if (submitError != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        submitError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.danger,
                        ),
                      ),
                    ],

                    const SizedBox(height: AppSpacing.lg),
                    FilledButton(
                      onPressed: isSaving
                          ? null
                          : () async {
                              final valid =
                                  AppFormHelpers.validateAndFocusFirstInvalid(
                                    formKey,
                                    [
                                      if (!isEditing)
                                        (
                                          node: emailFocus,
                                          isInvalid: () =>
                                              AppValidators.email(
                                                emailController.text,
                                              ) !=
                                              null,
                                        ),
                                      if (!isEditing)
                                        (
                                          node: passwordFocus,
                                          isInvalid: () =>
                                              AppValidators.strongPassword(
                                                passwordController.text,
                                                email: emailController.text,
                                              ) !=
                                              null,
                                        ),
                                      (
                                        node: nameFocus,
                                        isInvalid: () =>
                                            AppValidators.personName(
                                              nameController.text,
                                              label: 'Display name',
                                            ) !=
                                            null,
                                      ),
                                    ],
                                  );
                              if (!valid) return;

                              setSheetState(() {
                                isSaving = true;
                                submitError = null;
                              });

                              final cleanName =
                                  AppValidators.normalizePersonName(
                                    nameController.text,
                                  );

                              if (!isEditing) {
                                final result = await AppData.instance
                                    .createUser(
                                      email: AppValidators.normalizeEmail(
                                        emailController.text,
                                      ),
                                      password: passwordController.text,
                                      displayName: cleanName,
                                      role: role,
                                      permissions: permissions,
                                    );
                                if (!sheetCtx.mounted) return;
                                if (result.error != null) {
                                  setSheetState(() {
                                    isSaving = false;
                                    submitError = result.error;
                                  });
                                  return;
                                }
                                Navigator.pop(sheetCtx);
                                if (!mounted) return;
                                AppSnackbar.showSuccess(
                                  context,
                                  'User "$cleanName" created.',
                                );
                                _loadUsers();
                              } else {
                                final updErr = await AppData.instance
                                    .updateProfile(
                                      userId: existing.id,
                                      displayName: cleanName,
                                      role: role,
                                      active: active,
                                    );
                                if (!sheetCtx.mounted) return;
                                if (updErr != null) {
                                  setSheetState(() {
                                    isSaving = false;
                                    submitError = updErr;
                                  });
                                  return;
                                }

                                final permErr = await AppData.instance
                                    .setPermissions(
                                      existing.id,
                                      role == UserRole.admin
                                          ? {
                                              for (final m
                                                  in AppModuleKey.values)
                                                m: AccessLevel.edit,
                                            }
                                          : permissions,
                                    );
                                if (!sheetCtx.mounted) return;
                                if (permErr != null) {
                                  setSheetState(() {
                                    isSaving = false;
                                    submitError = permErr;
                                  });
                                  return;
                                }

                                Navigator.pop(sheetCtx);
                                if (!mounted) return;
                                AppSnackbar.showSuccess(
                                  context,
                                  'User "$cleanName" updated.',
                                );
                                _loadUsers();
                              }
                            },
                      child: isSaving
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(isEditing ? 'Save changes' : 'Create user'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _searchController.text.trim().toLowerCase();
    final filtered = _users.where((u) {
      if (query.isEmpty) return true;
      return u.displayName.toLowerCase().contains(query) ||
          u.email.toLowerCase().contains(query) ||
          u.role.label.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back, color: AppColors.inkWarm),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('User Management', style: theme.textTheme.titleLarge),
      ),
      body: PageContainer(
        maxWidth: 600,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.md,
                AppSpacing.xl,
                AppSpacing.sm,
              ),
              child: FilledButton.icon(
                onPressed: () => _openUserSheet(),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 22),
                label: const Text('Add user'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.xs,
                AppSpacing.xl,
                AppSpacing.sm,
              ),
              child: AppSearchBar(
                controller: _searchController,
                hintText: 'Search name, email, or role...',
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: _loading
                  ? ListView(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      children: const [
                        SkeletonCard(height: 84, lines: 2),
                        SizedBox(height: AppSpacing.md),
                        SkeletonCard(height: 84, lines: 2),
                        SizedBox(height: AppSpacing.md),
                        SkeletonCard(height: 84, lines: 2),
                      ],
                    )
                  : _loadError != null
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: EmptyState(
                        icon: Icons.error_outline,
                        title: 'Could not load users',
                        hint: _loadError,
                        action: FilledButton(
                          onPressed: _loadUsers,
                          child: const Text('Retry'),
                        ),
                      ),
                    )
                  : filtered.isEmpty
                  ? EmptyState(
                      icon: Icons.group_outlined,
                      title: query.isEmpty
                          ? 'No users found'
                          : 'No users matching "$query"',
                      hint: 'Tap "Add user" above to create an account.',
                    )
                  : RefreshIndicator(
                      onRefresh: _loadUsers,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.xl,
                          AppSpacing.sm,
                          AppSpacing.xl,
                          AppSpacing.xxl,
                        ),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.md),
                        itemBuilder: (context, index) {
                          final user = filtered[index];
                          return AppCard(
                            onTap: () => _openUserSheet(existing: user),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 64),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: user.role == UserRole.admin
                                        ? AppColors.softBurgundy
                                        : AppColors.neutralBg,
                                    child: Icon(
                                      user.role == UserRole.admin
                                          ? Icons.shield_outlined
                                          : Icons.person_outline,
                                      color: user.role == UserRole.admin
                                          ? AppColors.burgundy
                                          : AppColors.inkWarm,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          user.displayName.isNotEmpty
                                              ? user.displayName
                                              : 'Unnamed user',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleMedium,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          user.email,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        const SizedBox(height: AppSpacing.xs),
                                        Wrap(
                                          spacing: AppSpacing.sm,
                                          runSpacing: AppSpacing.xs,
                                          children: [
                                            _RolePill(role: user.role),
                                            StatusBadge(
                                              user.active
                                                  ? 'Active'
                                                  : 'Inactive',
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppColors.mutedWarm,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RolePill extends StatelessWidget {
  const _RolePill({required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) {
    final isAdmin = role == UserRole.admin;
    final isDark = AppColors.isDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isAdmin
            ? (isDark ? AppColors.darkSoftBurgundy : AppColors.softBurgundy)
            : (isDark ? AppColors.darkInfoBg : AppColors.infoBg),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        role.label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: isAdmin
              ? (isDark ? AppColors.darkMaroonAccent : AppColors.burgundy)
              : (isDark ? AppColors.darkInfoText : AppColors.infoText),
        ),
      ),
    );
  }
}

class _RoleChoiceButton extends StatelessWidget {
  const _RoleChoiceButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return selected
        ? FilledButton(
            onPressed: enabled ? onTap : null,
            child: Text(label),
          )
        : OutlinedButton(
            onPressed: enabled ? onTap : null,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.ofInk(context),
              side: BorderSide(color: AppColors.ofBorder(context)),
            ),
            child: Text(label),
          );
  }
}

class _LevelChip extends StatelessWidget {
  const _LevelChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.r16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          decoration: BoxDecoration(
            color: selected ? AppColors.burgundy : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.r16),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: theme.textTheme.labelMedium?.copyWith(
                color: selected ? Colors.white : AppColors.ofInk(context),
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
