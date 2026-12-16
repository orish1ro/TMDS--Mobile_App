import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  Future<void> _showTemporaryPasswordDialog({
    required String email,
    required String temporaryPassword,
  }) async {
    bool copied = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final theme = Theme.of(ctx);
          return AlertDialog(
            backgroundColor: AppColors.ofCard(ctx),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.r28),
            ),
            title: Row(
              children: [
                Icon(
                  Icons.key_rounded,
                  color: AppColors.ofMaroonAccent(ctx),
                  size: 22,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'User created',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 380,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Email',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.ofMuted(ctx),
                      ),
                    ),
                    const SizedBox(height: 2),
                    SelectableText(
                      email,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Temporary password',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.ofMuted(ctx),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.ofBackground(ctx),
                        borderRadius: BorderRadius.circular(AppRadius.r12),
                        border: Border.all(color: AppColors.ofBorder(ctx)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              temporaryPassword,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontFamily: 'monospace',
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                              ),
                            ),
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: temporaryPassword),
                              );
                              setDialogState(() => copied = true);
                            },
                            icon: Icon(
                              copied ? Icons.check_rounded : Icons.copy_rounded,
                              size: 18,
                            ),
                            label: Text(copied ? 'Copied' : 'Copy'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Share this with the staff. They must change it after first login.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.ofMuted(ctx),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Done'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openUserSheet({UserProfile? existing}) async {
    final isEditing = existing != null;
    final isSelf = existing?.id == AppData.instance.currentProfile?.id;

    final formKey = GlobalKey<FormState>();
    final emailController = TextEditingController(text: existing?.email ?? '');
    final nameController = TextEditingController(
      text: existing?.displayName ?? '',
    );

    final emailFocus = FocusNode();
    final nameFocus = FocusNode();

    UserRole role = existing?.role ?? UserRole.staff;
    bool active = existing?.active ?? true;
    bool isSaving = false;
    String? submitError;
    String? emailError;

    final Map<AppModuleKey, AccessLevel> permissions = {
      for (final mod in AppModuleKey.values)
        mod: existing?.permissions[mod] ?? AccessLevel.none,
    };

    final outcome = await showAppBottomSheet<
        ({
          bool isCreated,
          String email,
          String? displayName,
          String? temporaryPassword,
        })>(
      context: context,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final theme = Theme.of(ctx);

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
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.email],
                        onChanged: (_) {
                          if (emailError != null || submitError != null) {
                            setSheetState(() {
                              emailError = null;
                              submitError = null;
                            });
                          }
                        },
                        decoration: InputDecoration(
                          labelText: 'Email *',
                          hintText: 'e.g. staff@tmds.com',
                          prefixIcon: const Icon(Icons.email_outlined),
                          errorText: emailError,
                        ),
                        validator: (v) => AppValidators.email(v) != null
                            ? 'Enter a valid email'
                            : null,
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ] else ...[
                      Text(
                        existing.email,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.md),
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
                    ],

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
                              if (isSaving) return;
                              if (emailError != null) {
                                setSheetState(() => emailError = null);
                              }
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
                                      if (isEditing)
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
                                emailError = null;
                              });

                              bool didCloseSheet = false;
                              try {
                                if (!isEditing) {
                                  final normalizedEmail =
                                      AppValidators.normalizeEmail(
                                        emailController.text,
                                      );

                                  final existsLocally = _users.any(
                                    (u) =>
                                        u.email.trim().toLowerCase() ==
                                        normalizedEmail,
                                  );
                                  final existsInDb =
                                      existsLocally ||
                                      await AppData.instance.isEmailRegistered(
                                        normalizedEmail,
                                      );
                                  if (!sheetCtx.mounted) return;
                                  if (existsInDb) {
                                    setSheetState(() {
                                      emailError =
                                          'This email is already registered.';
                                    });
                                    emailFocus.requestFocus();
                                    return;
                                  }

                                  final result = await AppData.instance
                                      .createUser(
                                        email: normalizedEmail,
                                        role: role,
                                        permissions: permissions,
                                      );
                                  if (!sheetCtx.mounted) return;
                                  if (result.error != null) {
                                    if (AppData.isDuplicateEmailError(
                                      result.error,
                                    )) {
                                      setSheetState(() {
                                        emailError =
                                            'This email is already registered.';
                                      });
                                      emailFocus.requestFocus();
                                    } else {
                                      setSheetState(() {
                                        submitError = result.error;
                                      });
                                    }
                                    return;
                                  }
                                  didCloseSheet = true;
                                  Navigator.pop(sheetCtx, (
                                    isCreated: true,
                                    email: result.user?.email ?? normalizedEmail,
                                    displayName: result.user?.displayName,
                                    temporaryPassword: result.temporaryPassword,
                                  ));
                                } else {
                                  final cleanName =
                                      AppValidators.normalizePersonName(
                                        nameController.text,
                                      );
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
                                      submitError = permErr;
                                    });
                                    return;
                                  }

                                  didCloseSheet = true;
                                  Navigator.pop(sheetCtx, (
                                    isCreated: false,
                                    email: existing.email,
                                    displayName: cleanName,
                                    temporaryPassword: null,
                                  ));
                                }
                              } catch (e) {
                                if (sheetCtx.mounted) {
                                  setSheetState(() {
                                    submitError = e.toString();
                                  });
                                }
                              } finally {
                                if (!didCloseSheet && sheetCtx.mounted) {
                                  setSheetState(() => isSaving = false);
                                }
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

    if (!mounted || outcome == null) return;
    unawaited(_loadUsers());
    if (outcome.isCreated) {
      final tempPw = outcome.temporaryPassword;
      if (tempPw != null && tempPw.isNotEmpty) {
        await _showTemporaryPasswordDialog(
          email: outcome.email,
          temporaryPassword: tempPw,
        );
      } else {
        AppSnackbar.showSuccess(
          context,
          'User "${outcome.email}" created.',
        );
      }
    } else {
      AppSnackbar.showSuccess(
        context,
        'User "${outcome.displayName ?? outcome.email}" updated.',
      );
    }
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
