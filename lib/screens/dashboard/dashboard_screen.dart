import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../models/user_profile.dart';
import '../../services/app_data.dart';
import '../../widgets/app_card.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/money_text.dart';
import '../../widgets/page_container.dart';
import '../../widgets/skeleton_card.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/tmds_header.dart';
import '../customer/add_customer_screen.dart';
import '../help/help_screen.dart';
import '../module/cancellation_history_screen.dart';
import '../module/module_screen.dart';
import '../profile/profile_screen.dart';
import '../reports/reports_screen.dart';
import '../service/add_service_screen.dart';
import '../service/service_detail_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    this.onNavigateToCustomers,
    this.onNavigateToPayments,
    super.key,
  });

  final VoidCallback? onNavigateToCustomers;
  final VoidCallback? onNavigateToPayments;

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning,';
    if (hour < 18) return 'Good afternoon,';
    return 'Good evening,';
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

  String _nameInitials(String name) {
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
        final fullName = _fullName(data);
        final initials = _nameInitials(fullName);

        if (data.isLoading) {
          return Column(
            children: [
              TmdsHeader.home(
                title: _greeting(),
                roleLabel: fullName,
                avatarInitials: initials,
                bottomOverlapSpace: 0,
              ),
              Expanded(
                child: PageContainer(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pagePad,
                      AppSpacing.lg,
                      AppSpacing.pagePad,
                      112,
                    ),
                    children: const [
                      SkeletonCard(height: 112, lines: 2),
                      SizedBox(height: AppSpacing.md),
                      SkeletonCard(height: 96, lines: 2),
                      SizedBox(height: AppSpacing.md),
                      SkeletonCard(height: 96, lines: 2),
                    ],
                  ),
                ),
              ),
            ],
          );
        }

        if (data.loadError != null && data.bookings.isEmpty) {
          return Column(
            children: [
              TmdsHeader.home(
                title: _greeting(),
                roleLabel: fullName,
                avatarInitials: initials,
                bottomOverlapSpace: 0,
              ),
              Expanded(
                child: EmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: 'Could not load dashboard',
                  hint: data.loadError!,
                  action: FilledButton.icon(
                    onPressed: () => AppData.instance.initializeFromSupabase(),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Retry'),
                  ),
                ),
              ),
            ],
          );
        }

        final active = data.activeBookings;
        final revenue = active.fold<double>(
          0,
          (sum, b) => sum + b.actualAmountPaid,
        );
        final balanceDue = active.fold<double>(
          0,
          (sum, b) => sum + b.balance,
        );
        final pendingCount = active
            .where((b) => b.serviceStatus == 'Pending')
            .length;
        final workingCount = active
            .where(
              (b) =>
                  b.serviceStatus == 'In-Progress' ||
                  b.serviceStatus == 'In Progress' ||
                  b.serviceStatus == 'Working',
            )
            .length;

        final needsAttention = (active
                .where((b) => b.serviceStatus == 'Pending' || b.balance > 0)
                .toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
            .take(5)
            .toList();

        final canViewBookings = data.canView(AppModuleKey.bookings);
        final canViewPayments = data.canView(AppModuleKey.payments);
        final canViewRevenue =
            canViewPayments ||
            data.canView(AppModuleKey.reports) ||
            data.canView(AppModuleKey.dashboard);
        final showSummaryCard = canViewPayments || canViewRevenue;

        final shortcuts = <_ShortcutItem>[
          if (data.canEdit(AppModuleKey.bookings))
            _ShortcutItem(
              icon: Icons.add_circle_outline_rounded,
              label: 'Booking',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddCustomerScreen()),
              ),
            ),
          if (data.canView(AppModuleKey.services))
            _ShortcutItem(
              icon: Icons.auto_awesome_outlined,
              label: 'Services',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddServiceScreen()),
              ),
            ),
          if (data.canView(AppModuleKey.reports))
            _ShortcutItem(
              icon: Icons.bar_chart_rounded,
              label: 'Reports',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ReportsScreen()),
              ),
            ),
          if (data.canView(AppModuleKey.archives))
            _ShortcutItem(
              icon: Icons.inventory_2_outlined,
              label: 'Archives',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      const ModuleScreen(module: AppModule.archives),
                ),
              ),
            ),
        ];

        return ListView(
          padding: const EdgeInsets.only(bottom: 132),
          children: [
            TmdsHeader.home(
              title: _greeting(),
              roleLabel: fullName,
              avatarInitials: initials,
              bottomOverlapSpace: showSummaryCard ? 32 : 0,
              onHelpTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const HelpScreen()),
              ),
              onAvatarTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              ),
            ),

            PageContainer(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.pagePad,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Overlapping summary card: Revenue collected & Balance due
                    if (showSummaryCard)
                      Transform.translate(
                        offset: const Offset(0, -24),
                        child: AppCard(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (canViewRevenue)
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          'Revenue collected',
                                          style: theme.textTheme.labelMedium,
                                        ),
                                        const SizedBox(height: AppSpacing.xs),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: MoneyText(
                                            revenue,
                                            style: theme.textTheme.displayMedium
                                                ?.copyWith(
                                                  color: AppColors.ofMaroonAccent(
                                                    context,
                                                  ),
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (canViewRevenue && canViewPayments)
                                  VerticalDivider(
                                    width: AppSpacing.xl,
                                    thickness: 1,
                                    color: AppColors.ofBorder(context),
                                  ),
                                if (canViewPayments)
                                  Expanded(
                                    child: InkWell(
                                      onTap: onNavigateToPayments,
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.r12,
                                      ),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          minHeight: 48,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              'Balance due',
                                              style:
                                                  theme.textTheme.labelMedium,
                                            ),
                                            const SizedBox(
                                              height: AppSpacing.xs,
                                            ),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: MoneyText(
                                                balanceDue,
                                                style: theme
                                                    .textTheme
                                                    .displayMedium
                                                    ?.copyWith(
                                                      color: AppColors.ofInk(
                                                        context,
                                                      ),
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),

                    if (!showSummaryCard) const SizedBox(height: AppSpacing.xl),

                    // Pending & Working side by side
                    if (canViewBookings) ...[
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: StatCard(
                                label: 'Pending',
                                value: '$pendingCount',
                                icon: Icons.schedule_outlined,
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const ModuleScreen(
                                      module: AppModule.customers,
                                      initialFilter: 'Pending',
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: StatCard(
                                label: 'Working',
                                value: '$workingCount',
                                icon: Icons.autorenew_rounded,
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const ModuleScreen(
                                      module: AppModule.customers,
                                      initialFilter: 'In Progress',
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Builder(
                        builder: (context) {
                          final now = DateTime.now();
                          final cancelledThisMonth = data.cancelledBookings
                              .where((b) {
                                final dt = b.cancelledAt;
                                return dt != null &&
                                    dt.year == now.year &&
                                    dt.month == now.month;
                              })
                              .length;
                          return AppCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: 10,
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const CancellationHistoryScreen(),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.cancel_outlined,
                                  size: 18,
                                  color: AppColors.ofMuted(context),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    'Cancelled this month: $cancelledThisMonth',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: AppColors.ofMuted(context),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.xl),
                    ],

                    // 4-icon shortcut row
                    if (shortcuts.isNotEmpty) ...[
                      AppCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.md,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final item in shortcuts)
                              Expanded(child: _ShortcutTile(item: item)),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Builder(
                        builder: (context) {
                          final now = DateTime.now();
                          final cancelledThisMonth = data.cancelledBookings
                              .where((b) {
                                final dt = b.cancelledAt;
                                return dt != null &&
                                    dt.year == now.year &&
                                    dt.month == now.month;
                              })
                              .length;
                          return AppCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: 10,
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const CancellationHistoryScreen(),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.cancel_outlined,
                                  size: 18,
                                  color: AppColors.ofMuted(context),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    'Cancelled this month: $cancelledThisMonth',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: AppColors.ofMuted(context),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.xl),
                    ],

                    // Needs attention list
                    if (canViewBookings || canViewPayments) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Needs attention',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          if (canViewBookings && onNavigateToCustomers != null)
                            TextButton(
                              onPressed: onNavigateToCustomers,
                              child: const Text('See all'),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (needsAttention.isEmpty)
                        const AppCard(
                          child: EmptyState(
                            icon: Icons.check_circle_outline_rounded,
                            title: 'Nothing needs attention',
                            hint: 'All active bookings are paid and underway.',
                          ),
                        )
                      else
                        ...needsAttention.map(
                          (booking) => AppCard(
                            margin: const EdgeInsets.only(bottom: AppSpacing.md),
                            onTap: canViewBookings
                                ? () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ServiceDetailScreen(booking: booking),
                                    ),
                                  )
                                : null,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        booking.customerName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleSmall,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        booking.vehicleDisplay,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    StatusBadge(booking.serviceStatus),
                                    const SizedBox(height: AppSpacing.xs),
                                    MoneyText(
                                      booking.balance,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            color: booking.balance > 0
                                                ? AppColors.ofMaroonAccent(
                                                    context,
                                                  )
                                                : (AppColors.isDark(context)
                                                      ? AppColors.darkSuccessText
                                                      : AppColors.successText),
                                          ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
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

class _ShortcutItem {
  const _ShortcutItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({required this.item});

  final _ShortcutItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: item.onTap,
      borderRadius: BorderRadius.circular(AppRadius.r12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xs,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.ofSoftBurgundy(context),
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                ),
                child: Icon(
                  item.icon,
                  color: AppColors.ofMaroonAccent(context),
                  size: 22,
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontSize: 12,
                    color: AppColors.ofInk(context),
                    height: 1.2,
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
