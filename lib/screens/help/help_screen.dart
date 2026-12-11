import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/app_card.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/page_container.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/tmds_header.dart';
import '../../widgets/tmds_logo.dart';
import '../../widgets/tmds_search_bar.dart';
import 'help_content.dart';
import 'help_widgets.dart';

class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final TextEditingController _searchController = TextEditingController();
  final _gettingStartedKey = GlobalKey();
  final _userGuideKey = GlobalKey();
  final _faqKey = GlobalKey();
  final _glossaryKey = GlobalKey();
  final _aboutKey = GlobalKey();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _searchController.text.trim().toLowerCase();
    final isSearching = query.isNotEmpty;

    final filteredGuide = HelpContent.userGuideSections.where((s) {
      if (!isSearching) return true;
      return s.title.toLowerCase().contains(query) ||
          s.purpose.toLowerCase().contains(query) ||
          s.steps.any((st) => st.toLowerCase().contains(query)) ||
          (s.tip?.toLowerCase().contains(query) ?? false);
    }).toList();

    final filteredFaq = HelpContent.faqItems.where((f) {
      if (!isSearching) return true;
      return f.topic.toLowerCase().contains(query) ||
          f.question.toLowerCase().contains(query) ||
          f.answer.toLowerCase().contains(query);
    }).toList();

    final filteredStatuses = HelpContent.statusGlossary.where((st) {
      if (!isSearching) return true;
      return st.status.toLowerCase().contains(query) ||
          st.meaning.toLowerCase().contains(query);
    }).toList();

    final matchesGettingStarted =
        !isSearching ||
        'getting started'.contains(query) ||
        HelpContent.gettingStartedSteps.any(
          (s) => s.toLowerCase().contains(query),
        );

    final matchesAbout =
        !isSearching ||
        'about support contact'.contains(query) ||
        HelpContent.shopName.toLowerCase().contains(query);

    final noResults =
        isSearching &&
        !matchesGettingStarted &&
        filteredGuide.isEmpty &&
        filteredFaq.isEmpty &&
        filteredStatuses.isEmpty &&
        !matchesAbout;

    // Group FAQs by topic preserving order
    final faqTopics = <String>[];
    for (final item in filteredFaq) {
      if (!faqTopics.contains(item.topic)) {
        faqTopics.add(item.topic);
      }
    }

    return Scaffold(
      backgroundColor: AppColors.ofBackground(context),
      body: Column(
        children: [
          const TmdsHeader(
            title: 'Help & User Guide',
            showBack: true,
            bottomOverlapSpace: 26,
          ),
          Expanded(
            child: PageContainer(
              maxWidth: 600,
              child: Column(
                children: [
                  // Overlapping Search Bar
                  Transform.translate(
                    offset: const Offset(0, -24),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.pagePad,
                      ),
                      child: TmdsSearchBar(
                        controller: _searchController,
                        hintText: 'Search FAQ, guides, or statuses',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ),

                  // 3-column grid of icon tiles (hidden while searching)
                  if (!isSearching)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.pagePad,
                        0,
                        AppSpacing.pagePad,
                        AppSpacing.sm,
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _quickCard(
                                  icon: Icons.rocket_launch_outlined,
                                  label: 'Getting started',
                                  onTap: () => _scrollTo(_gettingStartedKey),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: _quickCard(
                                  icon: Icons.menu_book_outlined,
                                  label: 'User guide',
                                  onTap: () => _scrollTo(_userGuideKey),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: _quickCard(
                                  icon: Icons.help_outline_rounded,
                                  label: 'FAQ',
                                  onTap: () => _scrollTo(_faqKey),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: [
                              Expanded(
                                child: _quickCard(
                                  icon: Icons.label_outline_rounded,
                                  label: 'Statuses',
                                  onTap: () => _scrollTo(_glossaryKey),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: _quickCard(
                                  icon: Icons.info_outline_rounded,
                                  label: 'About',
                                  onTap: () => _scrollTo(_aboutKey),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              const Expanded(child: SizedBox.shrink()),
                            ],
                          ),
                        ],
                      ),
                    ),

            // Body content
            Expanded(
              child: noResults
                  ? const EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No help topics match your search',
                      hint:
                          'Try searching for booking, payment, commission, or archive.',
                    )
                  : SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.xl,
                        AppSpacing.sm,
                        AppSpacing.xl,
                        AppSpacing.xxl,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                        // 1. Getting Started
                        if (matchesGettingStarted) ...[
                          Container(
                            key: _gettingStartedKey,
                            child: AppCard(
                              padding: EdgeInsets.zero,
                              child: ExpansionTile(
                                initiallyExpanded: isSearching,
                                shape: const Border(),
                                tilePadding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                  vertical: AppSpacing.xs,
                                ),
                                childrenPadding: const EdgeInsets.fromLTRB(
                                  AppSpacing.lg,
                                  0,
                                  AppSpacing.lg,
                                  AppSpacing.lg,
                                ),
                                leading: Icon(
                                  Icons.rocket_launch_outlined,
                                  color: AppColors.ofMaroonAccent(context),
                                ),
                                title: Text(
                                  'Getting started',
                                  style: theme.textTheme.titleMedium,
                                ),
                                subtitle: Text(
                                  '5 quick steps to run your shop in TMDS',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                                children: [
                                  const Divider(
                                    height: 16,
                                    color: AppColors.border,
                                  ),
                                  StepList(
                                    steps: HelpContent.gettingStartedSteps,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                        ],

                        // 2. User Guide
                        if (filteredGuide.isNotEmpty) ...[
                          Container(
                            key: _userGuideKey,
                            child: const SectionHeader(
                              title: 'User guide',
                              subtitle: 'Step-by-step instructions per module',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          for (final section in filteredGuide) ...[
                            HelpSectionCard(
                              section: section,
                              initiallyExpanded: isSearching,
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          const SizedBox(height: AppSpacing.sm),
                        ],

                        // 3. FAQ
                        if (filteredFaq.isNotEmpty) ...[
                          Container(
                            key: _faqKey,
                            child: const SectionHeader(
                              title: 'Frequently asked questions',
                              subtitle: 'Common questions & exact app rules',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          for (final topic in faqTopics) ...[
                            Padding(
                              padding: const EdgeInsets.only(
                                left: 4,
                                bottom: AppSpacing.sm,
                              ),
                              child: Text(
                                topic.toUpperCase(),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ),
                            for (final item in filteredFaq.where(
                              (f) => f.topic == topic,
                            )) ...[
                              FaqTile(
                                item: item,
                                initiallyExpanded: isSearching,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                            const SizedBox(height: AppSpacing.md),
                          ],
                        ],

                        // 4. Status Glossary
                        if (filteredStatuses.isNotEmpty) ...[
                          Container(
                            key: _glossaryKey,
                            child: const SectionHeader(
                              title: 'Status glossary',
                              subtitle:
                                  'What each booking and payment badge means',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppCard(
                            padding: EdgeInsets.zero,
                            child: ExpansionTile(
                              initiallyExpanded: isSearching,
                              shape: const Border(),
                              tilePadding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.lg,
                                vertical: AppSpacing.xs,
                              ),
                              childrenPadding: const EdgeInsets.fromLTRB(
                                AppSpacing.lg,
                                0,
                                AppSpacing.lg,
                                AppSpacing.lg,
                              ),
                              leading: const Icon(
                                Icons.label_outline_rounded,
                                color: AppColors.burgundy,
                              ),
                              title: Text(
                                'View all ${filteredStatuses.length} statuses',
                                style: theme.textTheme.titleSmall,
                              ),
                              children: [
                                const Divider(
                                  height: 16,
                                  color: AppColors.border,
                                ),
                                for (int i = 0;
                                    i < filteredStatuses.length;
                                    i++) ...[
                                  if (i > 0)
                                    const Divider(
                                      height: 16,
                                      color: AppColors.border,
                                    ),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      StatusBadge(filteredStatuses[i].status),
                                      const SizedBox(width: AppSpacing.md),
                                      Expanded(
                                        child: Text(
                                          filteredStatuses[i].meaning,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: AppColors.inkWarm,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                        ],

                        // 5. About & Support
                        if (matchesAbout)
                          Container(
                            key: _aboutKey,
                            child: AppCard(
                              color: AppColors.cream,
                              borderColor: Colors.transparent,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const TmdsLogo(size: 48),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          HelpContent.appName,
                                          style: theme.textTheme.titleMedium,
                                        ),
                                        Text(
                                          HelpContent.shopName,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          HelpContent.appVersion,
                                          style: theme.textTheme.labelSmall,
                                        ),
                                        const SizedBox(height: AppSpacing.sm),
                                        Text(
                                          HelpContent.shopSupportContact,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: AppColors.inkWarm,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
            ),
          ],
        ),
      ),
          ),
        ],
      ),
    );
  }

  Widget _quickCard({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: AppColors.ofCard(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.r12),
          side: BorderSide(color: AppColors.ofBorder(context), width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.sm,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: AppColors.ofMaroonAccent(context),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontSize: 12,
                        color: AppColors.ofInk(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
