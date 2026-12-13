import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme/app_colors.dart';
import '../models/user_profile.dart';
import '../screens/admin/user_management_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/help/help_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/module/cancellation_history_screen.dart';
import '../screens/module/module_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/reports/reports_screen.dart';
import '../screens/service/add_service_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../services/app_data.dart';
import 'app_dialogs.dart';
import 'tmds_logo.dart';

class TmdsDrawer extends StatelessWidget {
  const TmdsDrawer({this.currentRoute = '', super.key});

  final String currentRoute;

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: AppColors.ofCard(context),
      surfaceTintColor: Colors.transparent,
      child: TmdsSideMenu(currentRoute: currentRoute, isInDrawer: true),
    );
  }
}

class TmdsSideMenu extends StatelessWidget {
  const TmdsSideMenu({
    required this.currentRoute,
    this.isInDrawer = false,
    this.isCollapsed = false,
    this.onToggleCollapse,
    super.key,
  });

  final String currentRoute;
  final bool isInDrawer;
  final bool isCollapsed;
  final VoidCallback? onToggleCollapse;

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Log out',
      message:
          'Are you sure you want to log out of TMDS? You will return to the login screen.',
      confirmLabel: 'Log out',
      icon: Icons.logout,
      isDanger: true,
    );
    if (!confirmed) return;

    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}
    AppData.instance.clearData();
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  void _closeDrawerIfNeeded(BuildContext context) {
    if (isInDrawer) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = isCollapsed ? 80.0 : 280.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: isInDrawer ? null : width,
      decoration: BoxDecoration(
        color: AppColors.ofCard(context),
        border: isInDrawer
            ? null
            : Border(right: BorderSide(color: AppColors.ofBorder(context))),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Profile Header
            Padding(
              padding: EdgeInsets.fromLTRB(
                isCollapsed ? 12 : 20,
                20,
                isCollapsed ? 12 : 16,
                16,
              ),
              child: isCollapsed
                  ? Column(
                      children: [
                        const TmdsLogo(size: 48),
                        if (onToggleCollapse != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          IconButton(
                            tooltip: 'Expand menu',
                            icon: const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.inkWarm,
                            ),
                            onPressed: onToggleCollapse,
                          ),
                        ],
                      ],
                    )
                  : Row(
                      children: [
                        const TmdsLogo(size: 52),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('TMDS', style: theme.textTheme.titleLarge),
                              const SizedBox(height: 2),
                              Text(
                                'admin@tmds.com',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (onToggleCollapse != null)
                          IconButton(
                            tooltip: 'Collapse menu',
                            icon: const Icon(
                              Icons.chevron_left_rounded,
                              color: AppColors.mutedWarm,
                            ),
                            onPressed: onToggleCollapse,
                          ),
                      ],
                    ),
            ),

            // Grouped Navigation Items
            Expanded(
              child: ListenableBuilder(
                listenable: AppData.instance,
                builder: (context, _) {
                  final data = AppData.instance;
                  return ListView(
                    padding: EdgeInsets.symmetric(
                      horizontal: isCollapsed ? 10 : 12,
                      vertical: 4,
                    ),
                    children: [
                      if (!isCollapsed &&
                          (data.canView(AppModuleKey.dashboard) ||
                              data.canView(AppModuleKey.bookings) ||
                              data.canView(AppModuleKey.services) ||
                              data.canView(AppModuleKey.payments)))
                        _sectionLabel('Operations'),
                      if (data.canView(AppModuleKey.dashboard))
                        _menuItem(
                          context: context,
                          icon: Icons.home_outlined,
                          selectedIcon: Icons.home_rounded,
                          label: 'Home',
                          isSelected:
                              currentRoute == 'Dashboard' ||
                              currentRoute == 'Home',
                          onTap: () {
                            _closeDrawerIfNeeded(context);
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const HomeScreen(initialIndex: 0),
                              ),
                              (route) => false,
                            );
                          },
                        ),
                      if (data.canView(AppModuleKey.bookings))
                        _menuItem(
                          context: context,
                          icon: Icons.people_outline_rounded,
                          selectedIcon: Icons.people_rounded,
                          label: 'Bookings',
                          isSelected:
                              currentRoute == 'Customers & Services' ||
                              currentRoute == 'Bookings',
                          onTap: () {
                            _closeDrawerIfNeeded(context);
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const HomeScreen(initialIndex: 1),
                              ),
                              (route) => false,
                            );
                          },
                        ),
                      if (data.canView(AppModuleKey.services))
                        _menuItem(
                          context: context,
                          icon: Icons.add_circle_outline_rounded,
                          selectedIcon: Icons.add_circle_rounded,
                          label: 'Add Service',
                          isSelected:
                              currentRoute == 'Add Service' ||
                              currentRoute == 'Add Service (Catalog)',
                          onTap: () {
                            _closeDrawerIfNeeded(context);
                            if (currentRoute == 'Add Service' ||
                                currentRoute == 'Add Service (Catalog)') {
                              return;
                            }
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const AddServiceScreen(),
                              ),
                            );
                          },
                        ),
                      if (data.canView(AppModuleKey.payments))
                        _menuItem(
                          context: context,
                          icon: Icons.receipt_long_outlined,
                          selectedIcon: Icons.receipt_long_rounded,
                          label: 'Payments',
                          isSelected: currentRoute == 'Payments',
                          onTap: () {
                            _closeDrawerIfNeeded(context);
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const HomeScreen(initialIndex: 2),
                              ),
                              (route) => false,
                            );
                          },
                        ),
                      if (data.canView(AppModuleKey.archives) ||
                          data.canView(AppModuleKey.bookings) ||
                          data.canView(AppModuleKey.employees) ||
                          data.canView(AppModuleKey.materials) ||
                          data.canView(AppModuleKey.reports) ||
                          data.isAdmin) ...[
                        const SizedBox(height: AppSpacing.md),
                        if (!isCollapsed) _sectionLabel('Records'),
                      ],
                      if (data.isAdmin || data.canView(AppModuleKey.bookings))
                        _menuItem(
                          context: context,
                          icon: Icons.cancel_outlined,
                          selectedIcon: Icons.cancel_rounded,
                          label: 'Cancellations',
                          isSelected: currentRoute == 'Cancellation history',
                          onTap: () {
                            _closeDrawerIfNeeded(context);
                            if (currentRoute == 'Cancellation history') return;
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const CancellationHistoryScreen(),
                              ),
                            );
                          },
                        ),
                      if (data.canView(AppModuleKey.archives))
                        _menuItem(
                          context: context,
                          icon: Icons.archive_outlined,
                          selectedIcon: Icons.archive_rounded,
                          label: 'Archives',
                          isSelected: currentRoute == 'Archives',
                          onTap: () {
                            _closeDrawerIfNeeded(context);
                            if (currentRoute == 'Archives') return;
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ModuleScreen(
                                  module: AppModule.archives,
                                ),
                              ),
                            );
                          },
                        ),
                      if (data.canView(AppModuleKey.employees))
                        _menuItem(
                          context: context,
                          icon: Icons.badge_outlined,
                          selectedIcon: Icons.badge_rounded,
                          label: 'Employees',
                          isSelected: currentRoute == 'Employees',
                          onTap: () {
                            _closeDrawerIfNeeded(context);
                            if (currentRoute == 'Employees') return;
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ModuleScreen(
                                  module: AppModule.employees,
                                ),
                              ),
                            );
                          },
                        ),
                      if (data.canView(AppModuleKey.materials))
                        _menuItem(
                          context: context,
                          icon: Icons.inventory_2_outlined,
                          selectedIcon: Icons.inventory_2_rounded,
                          label: 'Material Records',
                          isSelected: currentRoute == 'Material Records',
                          onTap: () {
                            _closeDrawerIfNeeded(context);
                            if (currentRoute == 'Material Records') return;
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ModuleScreen(
                                  module: AppModule.materials,
                                ),
                              ),
                            );
                          },
                        ),
                      if (data.canView(AppModuleKey.reports))
                        _menuItem(
                          context: context,
                          icon: Icons.bar_chart_outlined,
                          selectedIcon: Icons.bar_chart_rounded,
                          label: 'Reports',
                          isSelected: currentRoute == 'Reports',
                          onTap: () {
                            _closeDrawerIfNeeded(context);
                            if (currentRoute == 'Reports') return;
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ReportsScreen(),
                              ),
                            );
                          },
                        ),
                      if (data.isAdmin)
                        _menuItem(
                          context: context,
                          icon: Icons.manage_accounts_outlined,
                          selectedIcon: Icons.manage_accounts_rounded,
                          label: 'User Management',
                          isSelected: currentRoute == 'User Management',
                          onTap: () {
                            _closeDrawerIfNeeded(context);
                            if (currentRoute == 'User Management') return;
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const UserManagementScreen(),
                              ),
                            );
                          },
                        ),
                      const SizedBox(height: AppSpacing.md),
                      if (!isCollapsed) _sectionLabel('Account'),
                      _menuItem(
                        context: context,
                        icon: Icons.person_outline_rounded,
                        selectedIcon: Icons.person_rounded,
                        label: 'Profile',
                        isSelected: currentRoute == 'Profile',
                        onTap: () {
                          _closeDrawerIfNeeded(context);
                          if (currentRoute == 'Profile') return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ProfileScreen(),
                            ),
                          );
                        },
                      ),
                      _menuItem(
                        context: context,
                        icon: Icons.help_outline_rounded,
                        selectedIcon: Icons.help_rounded,
                        label: 'Help & User Guide',
                    isSelected: currentRoute == 'Help & User Guide',
                    onTap: () {
                      _closeDrawerIfNeeded(context);
                      if (currentRoute == 'Help & User Guide') return;
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const HelpScreen(),
                        ),
                      );
                    },
                  ),
                ],
              );
                },
              ),
            ),

            // Bottom pinned Settings & Log out
            const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isCollapsed ? 10 : 12,
                vertical: 8,
              ),
              child: Column(
                children: [
                  _menuItem(
                    context: context,
                    icon: Icons.settings_outlined,
                    selectedIcon: Icons.settings_rounded,
                    label: 'Settings',
                    isSelected: currentRoute == 'Settings',
                    onTap: () {
                      _closeDrawerIfNeeded(context);
                      if (currentRoute == 'Settings') return;
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SettingsScreen(),
                        ),
                      );
                    },
                  ),
                  _menuItem(
                    context: context,
                    icon: Icons.logout_rounded,
                    selectedIcon: Icons.logout_rounded,
                    label: 'Log out',
                    isSelected: false,
                    isDanger: true,
                    onTap: () => _confirmLogout(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.0,
          color: AppColors.mutedWarm,
        ),
      ),
    );
  }

  Widget _menuItem({
    required BuildContext context,
    required IconData icon,
    required IconData selectedIcon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    bool isDanger = false,
  }) {
    final fg = isSelected
        ? Colors.white
        : isDanger
            ? AppColors.danger
            : AppColors.inkWarm;

    final item = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        button: true,
        selected: isSelected,
        label: label,
        child: Tooltip(
          message: label,
          child: Material(
            color: isSelected ? AppColors.inkWarm : Colors.transparent,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCollapsed ? 0 : 16,
                    vertical: 12,
                  ),
                  child: isCollapsed
                      ? Center(
                          child: Icon(
                            isSelected ? selectedIcon : icon,
                            color: fg,
                            size: 22,
                          ),
                        )
                      : Row(
                          children: [
                            Icon(
                              isSelected ? selectedIcon : icon,
                              color: fg,
                              size: 20,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: isSelected || isDanger
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  fontSize: 14,
                                  color: fg,
                                ),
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
    );

    return item;
  }
}
