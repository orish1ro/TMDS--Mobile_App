import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../models/user_profile.dart';
import '../../services/app_data.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/floating_nav_bar.dart';
import '../customer/add_customer_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../module/module_screen.dart';
import 'more_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({this.initialIndex = 0, super.key});
  final int initialIndex;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late int selectedIndex;
  bool _isRailCollapsed = true;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    selectedIndex = widget.initialIndex.clamp(0, 3);
  }

  void openDrawerModule(AppModule module) {
    Navigator.pop(context);
    if (module == AppModule.customers || module == AppModule.services) {
      setState(() => selectedIndex = 1);
    } else if (module == AppModule.payments) {
      setState(() => selectedIndex = 2);
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ModuleScreen(module: module)),
      );
    }
  }

  Future<void> _openAddCustomer() async {
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AddCustomerScreen()),
    );
    if (added == true && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final titles = [
      'Home',
      'Bookings',
      'Payments',
      'More',
    ];
    final data = AppData.instance;

    return ListenableBuilder(
      listenable: data,
      builder: (context, _) {
        final showHome = data.canView(AppModuleKey.dashboard);
        final showBookings = data.canView(AppModuleKey.bookings);
        final showPayments = data.canView(AppModuleKey.payments);
        final canCreateBooking = data.canEdit(AppModuleKey.bookings);

        final allowedIndices = <int>[
          if (showHome) 0,
          if (showBookings) 1,
          if (showPayments) 2,
          3,
        ];
        final effectiveIndex = allowedIndices.contains(selectedIndex)
            ? selectedIndex
            : allowedIndices.first;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 900;
            final bottomInset = isWide
                ? 0.0
                : 100.0 + MediaQuery.paddingOf(context).bottom;

            final pages = [
              DashboardScreen(
                onNavigateToCustomers: showBookings
                    ? () => setState(() => selectedIndex = 1)
                    : null,
                onNavigateToPayments: showPayments
                    ? () => setState(() => selectedIndex = 2)
                    : null,
              ),
              Padding(
                padding: EdgeInsets.only(bottom: bottomInset),
                child: const ModuleScreen(
                  module: AppModule.customers,
                  embedded: true,
                ),
              ),
              Padding(
                padding: EdgeInsets.only(bottom: bottomInset),
                child: const ModuleScreen(
                  module: AppModule.payments,
                  embedded: true,
                ),
              ),
              Padding(
                padding: EdgeInsets.only(bottom: bottomInset),
                child: const MoreScreen(),
              ),
            ];

            final content = IndexedStack(
              index: effectiveIndex,
              children: pages,
            );

            if (isWide) {
              return Scaffold(
                key: _scaffoldKey,
                backgroundColor: AppColors.background,
                body: Row(
                  children: [
                    TmdsSideMenu(
                      currentRoute: titles[effectiveIndex],
                      isCollapsed: _isRailCollapsed,
                      onToggleCollapse: () =>
                          setState(() => _isRailCollapsed = !_isRailCollapsed),
                    ),
                    Expanded(
                      child: Scaffold(
                        backgroundColor: AppColors.ofBackground(context),
                        body: content,
                      ),
                    ),
                  ],
                ),
              );
            }

            return Scaffold(
              key: _scaffoldKey,
              extendBody: true,
              backgroundColor: AppColors.ofBackground(context),
              body: content,
              bottomNavigationBar: FloatingNavBar(
                selectedIndex: effectiveIndex,
                showHome: showHome,
                showBookings: showBookings,
                showNew: canCreateBooking,
                showPayments: showPayments,
                onSelectTab: (index) => setState(() => selectedIndex = index),
                onAddPressed: _openAddCustomer,
              ),
            );
          },
        );
      },
    );
  }
}
