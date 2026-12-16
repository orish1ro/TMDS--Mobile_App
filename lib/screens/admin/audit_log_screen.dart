import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../models/audit_log.dart';
import '../../models/user_profile.dart';
import '../../services/app_data.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_filter_chips.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/page_container.dart';
import '../../widgets/skeleton_card.dart';
import '../../widgets/tmds_header.dart';

class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key});

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  static const int _pageSize = 25;

  final List<AuditLogEntry> _entries = [];
  List<UserProfile> _users = [];

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _loadError;
  int _page = 0;

  String? _selectedUserId; // null = all users, '__system__' = system
  String _selectedAction = 'all';
  String _datePreset = 'All'; // 'All', 'Today', '7 days', '30 days', 'Custom'
  DateTimeRange? _customRange;

  @override
  void initState() {
    super.initState();
    if (AppData.instance.isAdmin) {
      _loadUsers();
      _loadFirstPage();
    } else {
      _loading = false;
    }
  }

  Future<void> _loadUsers() async {
    try {
      final list = await AppData.instance.listProfiles();
      if (!mounted) return;
      setState(() => _users = list);
    } catch (_) {
      // Non-fatal: filter still works with "All users"
    }
  }

  ({DateTime? start, DateTime? end}) _effectiveDateRange() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_datePreset) {
      case 'Today':
        return (start: today, end: today);
      case '7 days':
        return (start: today.subtract(const Duration(days: 6)), end: today);
      case '30 days':
        return (start: today.subtract(const Duration(days: 29)), end: today);
      case 'Custom':
        if (_customRange != null) {
          return (start: _customRange!.start, end: _customRange!.end);
        }
        return (start: null, end: null);
      default:
        return (start: null, end: null);
    }
  }

  Future<void> _loadFirstPage() async {
    setState(() {
      _loading = true;
      _loadError = null;
      _page = 0;
      _entries.clear();
      _hasMore = false;
    });
    await _fetchPage(0, replace: true);
  }

  Future<void> _loadNextPage() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    await _fetchPage(_page + 1, replace: false);
  }

  Future<void> _fetchPage(int page, {required bool replace}) async {
    final range = _effectiveDateRange();
    try {
      final res = await AppData.instance.fetchAuditLogs(
        userId: _selectedUserId,
        action: _selectedAction,
        startDate: range.start,
        endDate: range.end,
        page: page,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        if (replace) {
          _entries
            ..clear()
            ..addAll(res.items);
        } else {
          _entries.addAll(res.items);
        }
        _page = page;
        _hasMore = res.hasMore;
        _loading = false;
        _loadingMore = false;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _loadError = e.toString();
      });
    }
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final initial = _customRange ??
        DateTimeRange(
          start: DateTime(now.year, now.month, now.day).subtract(
            const Duration(days: 6),
          ),
          end: DateTime(now.year, now.month, now.day),
        );

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year, now.month, now.day).add(
        const Duration(days: 1),
      ),
      initialDateRange: initial,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _customRange = picked;
      _datePreset = 'Custom';
    });
    await _loadFirstPage();
  }

  void _onDatePresetSelected(String preset) {
    if (preset == 'Custom') {
      _pickCustomDateRange();
      return;
    }
    setState(() {
      _datePreset = preset;
      if (preset != 'Custom') {
        _customRange = null;
      }
    });
    _loadFirstPage();
  }

  String _formatShortDate(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  Color _actionAccent(BuildContext context, String action) {
    final isDark = AppColors.isDark(context);
    switch (action) {
      case 'create':
      case 'reactivate':
      case 'restore':
        return isDark ? AppColors.darkSuccessText : AppColors.success;
      case 'delete':
      case 'cancel':
      case 'void':
      case 'deactivate':
        return AppColors.danger;
      case 'archive':
        return isDark ? AppColors.darkWarningText : AppColors.warning;
      default:
        return AppColors.ofMaroonAccent(context);
    }
  }

  Color _actionBg(BuildContext context, String action) {
    final isDark = AppColors.isDark(context);
    switch (action) {
      case 'create':
      case 'reactivate':
      case 'restore':
        return isDark ? AppColors.darkSuccessBg : AppColors.successBg;
      case 'delete':
      case 'cancel':
      case 'void':
      case 'deactivate':
        return isDark ? AppColors.darkDangerBg : AppColors.dangerBg;
      case 'archive':
        return isDark ? AppColors.darkWarningBg : AppColors.warningBg;
      default:
        return AppColors.ofSoftBurgundy(context);
    }
  }

  IconData _actionIcon(String action) {
    switch (action) {
      case 'create':
        return Icons.add_circle_outline_rounded;
      case 'delete':
        return Icons.delete_outline_rounded;
      case 'cancel':
        return Icons.cancel_outlined;
      case 'void':
        return Icons.block_rounded;
      case 'deactivate':
        return Icons.person_off_outlined;
      case 'reactivate':
        return Icons.check_circle_outline_rounded;
      case 'archive':
        return Icons.archive_outlined;
      case 'restore':
        return Icons.unarchive_outlined;
      default:
        return Icons.edit_outlined;
    }
  }

  void _openDetailSheet(AuditLogEntry entry) {
    final diffs = entry.computeDiffs();
    final changedDiffs = diffs.where((d) => d.changed).toList();
    final unchangedDiffs = diffs.where((d) => !d.changed).toList();
    bool showUnchanged = changedDiffs.isEmpty;

    showAppBottomSheet<void>(
      context: context,
      maxWidth: 620,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final theme = Theme.of(ctx);
            final accent = _actionAccent(ctx, entry.action);
            final bg = _actionBg(ctx, entry.action);

            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.82,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(AppRadius.r12),
                          ),
                          child: Icon(
                            _actionIcon(entry.action),
                            color: accent,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${entry.actionLabel} • ${entry.tableLabel}',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                entry.formatLocalTimestamp(),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.ofBackground(ctx),
                        borderRadius: BorderRadius.circular(AppRadius.r12),
                        border: Border.all(color: AppColors.ofBorder(ctx)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.summaryLine(),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _MetaRow(label: 'Actor', value: entry.actorDisplay),
                          _MetaRow(label: 'Table', value: entry.tableName),
                          _MetaRow(
                            label: 'Record ID',
                            value: entry.recordId.isEmpty
                                ? '—'
                                : entry.recordId,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      entry.action == 'create'
                          ? 'Created values'
                          : (entry.action == 'delete'
                                ? 'Deleted values'
                                : 'Before & After'),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (changedDiffs.isEmpty && unchangedDiffs.isEmpty)
                      Text(
                        'No field snapshot recorded.',
                        style: theme.textTheme.bodySmall,
                      )
                    else ...[
                      for (final diff in changedDiffs)
                        _DiffRowCard(diff: diff, highlightChange: true),
                      if (unchangedDiffs.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        TextButton.icon(
                          onPressed: () => setSheetState(
                            () => showUnchanged = !showUnchanged,
                          ),
                          icon: Icon(
                            showUnchanged
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 18,
                          ),
                          label: Text(
                            showUnchanged
                                ? 'Hide unchanged fields (${unchangedDiffs.length})'
                                : 'Show unchanged fields (${unchangedDiffs.length})',
                          ),
                        ),
                        if (showUnchanged)
                          for (final diff in unchangedDiffs)
                            _DiffRowCard(diff: diff, highlightChange: false),
                      ],
                    ],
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
    final data = AppData.instance;

    if (!data.isAdmin) {
      return Scaffold(
        backgroundColor: AppColors.ofBackground(context),
        body: const PageContainer(
          child: Column(
            children: [
              TmdsHeader(title: 'Audit Log', showBack: true),
              Expanded(
                child: EmptyState(
                  icon: Icons.lock_outline_rounded,
                  title: 'Admin access required',
                  hint: 'Only active admins can view the audit log.',
                ),
              ),
            ],
          ),
        ),
      );
    }

    final hasActiveFilters =
        _selectedUserId != null ||
        _selectedAction != 'all' ||
        _datePreset != 'All';

    return Scaffold(
      backgroundColor: AppColors.ofBackground(context),
      body: PageContainer(
        child: Column(
          children: [
            TmdsHeader(
              title: 'Audit Log',
              subtitle: 'Track admin & staff activity',
              showBack: true,
              trailing: IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                onPressed: _loadFirstPage,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pagePad,
                AppSpacing.md,
                AppSpacing.pagePad,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // User filter dropdown
                  InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Filter by user',
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.xs,
                      ),
                      filled: true,
                      fillColor: AppColors.ofCard(context),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String?>(
                        value: _selectedUserId,
                        isExpanded: true,
                        isDense: true,
                        dropdownColor: AppColors.ofCard(context),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All users'),
                          ),
                          for (final u in _users)
                            DropdownMenuItem<String?>(
                              value: u.id,
                              child: Text(
                                '${u.displayName} (${u.role.label})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          const DropdownMenuItem<String?>(
                            value: '__system__',
                            child: Text('System'),
                          ),
                        ],
                        onChanged: (val) {
                          setState(() => _selectedUserId = val);
                          _loadFirstPage();
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),

                  // Date range filter (local time)
                  AppSegmentedFilter<String>(
                    selected: _datePreset,
                    onSelected: _onDatePresetSelected,
                    items: const [
                      AppFilterChipItem(value: 'All', label: 'All'),
                      AppFilterChipItem(value: 'Today', label: 'Today'),
                      AppFilterChipItem(value: '7 days', label: '7d'),
                      AppFilterChipItem(value: '30 days', label: '30d'),
                      AppFilterChipItem(value: 'Custom', label: 'Range'),
                    ],
                  ),
                  if (_datePreset == 'Custom' && _customRange != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        Icon(
                          Icons.date_range_rounded,
                          size: 16,
                          color: AppColors.ofMaroonAccent(context),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            '${_formatShortDate(_customRange!.start)} – ${_formatShortDate(_customRange!.end)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _pickCustomDateRange,
                          child: const Text('Change'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),

                  // Action filter chips
                  AppFilterChips<String>(
                    selected: _selectedAction,
                    onSelected: (val) {
                      setState(() => _selectedAction = val);
                      _loadFirstPage();
                    },
                    items: const [
                      AppFilterChipItem(value: 'all', label: 'All actions'),
                      AppFilterChipItem(value: 'create', label: 'Create'),
                      AppFilterChipItem(value: 'update', label: 'Update'),
                      AppFilterChipItem(value: 'delete', label: 'Delete'),
                      AppFilterChipItem(value: 'cancel', label: 'Cancel'),
                      AppFilterChipItem(value: 'void', label: 'Void'),
                      AppFilterChipItem(
                        value: 'deactivate',
                        label: 'Deactivate',
                      ),
                      AppFilterChipItem(
                        value: 'reactivate',
                        label: 'Reactivate',
                      ),
                      AppFilterChipItem(value: 'archive', label: 'Archive'),
                      AppFilterChipItem(value: 'restore', label: 'Restore'),
                    ],
                  ),
                  if (hasActiveFilters) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _selectedUserId = null;
                            _selectedAction = 'all';
                            _datePreset = 'All';
                            _customRange = null;
                          });
                          _loadFirstPage();
                        },
                        icon: const Icon(Icons.clear_all_rounded, size: 16),
                        label: const Text('Clear filters'),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            Expanded(
              child: _loading
                  ? ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.pagePad,
                        AppSpacing.sm,
                        AppSpacing.pagePad,
                        AppSpacing.xl,
                      ),
                      children: const [
                        SkeletonCard(height: 84, lines: 2),
                        SizedBox(height: AppSpacing.md),
                        SkeletonCard(height: 84, lines: 2),
                        SizedBox(height: AppSpacing.md),
                        SkeletonCard(height: 84, lines: 2),
                      ],
                    )
                  : _loadError != null
                  ? EmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'Could not load audit log',
                      hint: _loadError!,
                      action: FilledButton.icon(
                        onPressed: _loadFirstPage,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Retry'),
                      ),
                    )
                  : _entries.isEmpty
                  ? EmptyState(
                      icon: Icons.history_rounded,
                      title: 'No audit entries found',
                      hint: hasActiveFilters
                          ? 'Try clearing or adjusting your filters.'
                          : 'Changes to bookings, payments, services, materials, and users will appear here.',
                    )
                  : RefreshIndicator(
                      onRefresh: _loadFirstPage,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.pagePad,
                          AppSpacing.xs,
                          AppSpacing.pagePad,
                          AppSpacing.xl,
                        ),
                        itemCount: _entries.length + (_hasMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _entries.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.md,
                              ),
                              child: Center(
                                child: _loadingMore
                                    ? const CircularProgressIndicator()
                                    : OutlinedButton.icon(
                                        onPressed: _loadNextPage,
                                        icon: const Icon(
                                          Icons.expand_more_rounded,
                                        ),
                                        label: const Text('Load more'),
                                      ),
                              ),
                            );
                          }

                          final entry = _entries[index];
                          final accent = _actionAccent(context, entry.action);
                          final bg = _actionBg(context, entry.action);
                          final subtitle = entry.recordSummary;

                          return AppCard(
                            margin: const EdgeInsets.only(
                              bottom: AppSpacing.md,
                            ),
                            onTap: () => _openDetailSheet(entry),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: bg,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.r12,
                                    ),
                                  ),
                                  child: Icon(
                                    _actionIcon(entry.action),
                                    color: accent,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.summaryLine(),
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.ofInk(context),
                                            ),
                                      ),
                                      if (subtitle != null &&
                                          subtitle.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          subtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                      const SizedBox(height: AppSpacing.xs),
                                      Wrap(
                                        spacing: AppSpacing.xs,
                                        runSpacing: AppSpacing.xs,
                                        children: [
                                          _MiniPill(
                                            label: entry.actionLabel,
                                            color: accent,
                                            background: bg,
                                          ),
                                          _MiniPill(
                                            label: entry.tableLabel,
                                            color: AppColors.ofMuted(context),
                                            background: AppColors.ofBackground(
                                              context,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.ofMuted(context),
                                ),
                              ],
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

class _MiniPill extends StatelessWidget {
  const _MiniPill({
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.ofMuted(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.ofInk(context),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiffRowCard extends StatelessWidget {
  const _DiffRowCard({required this.diff, required this.highlightChange});

  final AuditFieldDiff diff;
  final bool highlightChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = AppColors.isDark(context);
    final beforeText = AuditLogEntry.formatValue(diff.before);
    final afterText = AuditLogEntry.formatValue(diff.after);

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: highlightChange
            ? AppColors.ofCard(context)
            : AppColors.ofBackground(context),
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(
          color: highlightChange
              ? AppColors.ofMaroonAccent(context).withValues(alpha: 0.35)
              : AppColors.ofBorder(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AuditLogEntry.formatFieldName(diff.field),
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.ofInk(context),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (diff.changed) ...[
            if (diff.before != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                margin: const EdgeInsets.only(bottom: 4),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkDangerBg : AppColors.dangerBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Before: $beforeText',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.danger,
                  ),
                ),
              ),
            if (diff.after != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSuccessBg : AppColors.successBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'After: $afterText',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark
                        ? AppColors.darkSuccessText
                        : AppColors.successText,
                  ),
                ),
              ),
          ] else
            Text(
              afterText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.ofMuted(context),
              ),
            ),
        ],
      ),
    );
  }
}
