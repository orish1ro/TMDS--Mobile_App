import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../models/user_profile.dart';
import '../../services/app_data.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/gradient_header.dart';
import '../../widgets/page_container.dart';
import '../admin/user_management_screen.dart';
import '../auth/login_screen.dart';
import '../help/help_screen.dart';
import '../module/cancellation_history_screen.dart';
import '../module/module_screen.dart';
import '../profile/profile_screen.dart';
import '../reports/reports_screen.dart';
import '../service/add_service_screen.dart';
import '../settings/settings_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Log out?',
      message: 'You will be signed out of TMDS on this device.',
      confirmLabel: 'Log out',
      icon: Icons.logout,
      isDanger: true,
    );
    if (!confirmed || !context.mounted) return;
    await Supabase.instance.client.auth.signOut();
    AppData.instance.clearData();
    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  String _fullName(AppData data) {
    final p = data.currentProfile;
    if (p != null && p.displayName.trim().isNotEmpty) {
      return p.displayName.trim();
    }
    final user = Supabase.instance.client.auth.currentUser;
    final metaFull = user?.userMetadata?['full_name']?.toString().trim();
    if (metaFull != null && metaFull.isNotEmpty) return metaFull;
    final metaName = user?.userMetadata?['name']?.toString().trim();
    if (metaName != null && metaName.isNotEmpty) return metaName;
    final emailPrefix = user?.email?.split('@').first.trim();
    if (emailPrefix != null && emailPrefix.isNotEmpty) return emailPrefix;
    return 'User';
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    return ListenableBuilder(
      listenable: data,
      builder: (context, _) {
        final theme = Theme.of(context);
        final operationRows = <Widget>[
          if (data.canView(AppModuleKey.employees))
            _MoreRow(
              icon: Icons.badge_outlined,
              title: 'Employees',
              subtitle: 'Manage crew, cash advances & payouts',
              onTap: () => _push(
                context,
                const ModuleScreen(module: AppModule.employees),
              ),
            ),
          if (data.canView(AppModuleKey.materials))
            _MoreRow(
              icon: Icons.inventory_2_outlined,
              title: 'Material Records',
              subtitle: 'Track supplies & receipt photos',
              onTap: () => _push(
                context,
                const ModuleScreen(module: AppModule.materials),
              ),
            ),
          if (data.canView(AppModuleKey.services))
            _MoreRow(
              icon: Icons.miscellaneous_services_outlined,
              title: 'Service catalog',
              subtitle: 'Add or edit standard detailing services',
              onTap: () => _push(context, const AddServiceScreen()),
            ),
        ];

        final recordRows = <Widget>[
          if (data.canView(AppModuleKey.archives))
            _MoreRow(
              icon: Icons.archive_outlined,
              title: 'Archives',
              subtitle: 'View or restore archived records',
              onTap: () => _push(
                context,
                const ModuleScreen(module: AppModule.archives),
              ),
            ),
          if (data.isAdmin || data.canView(AppModuleKey.bookings))
            _MoreRow(
              icon: Icons.cancel_outlined,
              title: 'Cancellations',
              subtitle: 'View cancelled bookings & audit trail',
              onTap: () => _push(context, const CancellationHistoryScreen()),
            ),
          if (data.canView(AppModuleKey.reports))
            _MoreRow(
              icon: Icons.bar_chart_rounded,
              title: 'Reports',
              subtitle: 'Revenue, balances & date summaries',
              onTap: () => _push(context, const ReportsScreen()),
            ),
        ];

        final adminRows = <Widget>[
          if (data.isAdmin)
            _MoreRow(
              icon: Icons.manage_accounts_outlined,
              title: 'User Management',
              subtitle: 'Add users and choose what they can open',
              onTap: () => _push(context, const UserManagementScreen()),
            ),
        ];

        final fullName = _fullName(data);
        final roleLabel =
            data.currentProfile?.role.label ??
            (data.isAdmin ? 'Admin' : 'Staff');

        return ListView(
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            const GradientHeader(
              horizontalPadding: 18,
              topExtraPadding: 12,
              bottomPadding: 34,
              bottomRadius: 24,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'More',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.2,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Shop tools and records',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
            PageContainer(
              maxWidth: 600,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pagePad,
                  0,
                  AppSpacing.pagePad,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Transform.translate(
                      offset: const Offset(0, -22),
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.ofCard(context),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: AppShadows.softCard,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _push(context, const ProfileScreen()),
                            borderRadius: BorderRadius.circular(14),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: AppColors.burgundy,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      _initials(fullName),
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          fullName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.ofInk(context),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          roleLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: AppColors.ofMuted(context),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Icon(
                                    Icons.chevron_right,
                                    color: AppColors.ofMuted(context),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (operationRows.isNotEmpty) ...[
                      _SectionLabel('Operations', theme),
                      const SizedBox(height: AppSpacing.sm),
                      _MoreGroupCard(rows: operationRows),
                      const SizedBox(height: AppSpacing.xl),
                    ],
                    if (recordRows.isNotEmpty) ...[
                      _SectionLabel('Records', theme),
                      const SizedBox(height: AppSpacing.sm),
                      _MoreGroupCard(rows: recordRows),
                      const SizedBox(height: AppSpacing.xl),
                    ],
                    if (adminRows.isNotEmpty) ...[
                      _SectionLabel('Admin', theme),
                      const SizedBox(height: AppSpacing.sm),
                      _MoreGroupCard(rows: adminRows),
                      const SizedBox(height: AppSpacing.xl),
                    ],
                    _SectionLabel('Account & App', theme),
                    const SizedBox(height: AppSpacing.sm),
                    _MoreGroupCard(
                      rows: [
                        _MoreRow(
                          icon: Icons.person_outline_rounded,
                          title: 'Profile',
                          subtitle: 'View or edit your admin details',
                          onTap: () => _push(context, const ProfileScreen()),
                        ),
                        _MoreRow(
                          icon: Icons.settings_outlined,
                          title: 'Settings',
                          subtitle: 'Text size, password & app preferences',
                          onTap: () => _push(context, const SettingsScreen()),
                        ),
                        _MoreRow(
                          icon: Icons.help_outline_rounded,
                          title: 'Help & User Guide',
                          subtitle: 'Step-by-step manual & FAQs',
                          onTap: () => _push(context, const HelpScreen()),
                        ),
                        _MoreRow(
                          icon: Icons.logout_rounded,
                          title: 'Log out',
                          subtitle: 'Sign out of your TMDS session',
                          isDanger: true,
                          onTap: () => _confirmLogout(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MoreRow extends StatelessWidget {
  const _MoreRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.isDanger = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool isDanger;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = AppColors.isDark(context);
    final color = isDanger ? AppColors.danger : AppColors.ofMaroonAccent(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: ListTile(
        minTileHeight: 64,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xs,
        ),
        onTap: onTap,
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: isDanger
                ? (isDark ? AppColors.darkDangerBg : AppColors.dangerBg)
                : AppColors.ofSoftBurgundy(context),
            borderRadius: BorderRadius.circular(AppRadius.r12),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        title: Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            color: isDanger ? AppColors.danger : AppColors.ofInk(context),
          ),
        ),
        subtitle: Text(
          subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: isDanger ? AppColors.danger : AppColors.ofMuted(context),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title, this.theme);

  final String title;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: theme.textTheme.titleMedium,
    );
  }
}

class _MoreGroupCard extends StatelessWidget {
  const _MoreGroupCard({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0) const _RowDivider(),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: AppSpacing.lg,
      endIndent: AppSpacing.lg,
      color: AppColors.ofBorder(context),
    );
  }
}
