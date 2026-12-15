import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/data/auth_error_mapper.dart';
import '../../features/auth/providers/auth_providers.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/history/presentation/history_screen.dart';
import '../../features/schedule/presentation/schedule_screen.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Canonical tab indices for [AppShell] navigation (shared with push tap
/// deep-linking in Phase 7).
abstract final class AppTabIndex {
  static const int home = 0;
  static const int schedule = 1;
  static const int history = 2;
  static const int count = 3;
}

/// Manages the active bottom-navigation tab index in [AppShell].
class SelectedTabNotifier extends Notifier<int> {
  @override
  int build() => AppTabIndex.home;

  void setTab(int index) {
    if (index >= 0 && index < AppTabIndex.count) {
      state = index;
    }
  }
}

/// Global tab selection state so notifications or child screens can switch tabs.
final selectedTabProvider = NotifierProvider<SelectedTabNotifier, int>(
  SelectedTabNotifier.new,
);

/// Main authenticated navigation shell aligned with Figma `Bottom Nav` (`3:84`).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool _isSigningOut = false;

  static const List<String> _tabTitles = <String>[
    'Peeder',
    'Schedule',
    'History',
  ];

  static const List<Widget> _pages = <Widget>[
    DashboardScreen(),
    ScheduleScreen(),
    HistoryScreen(),
  ];

  Future<void> _signOut() async {
    if (_isSigningOut) {
      return;
    }
    setState(() {
      _isSigningOut = true;
    });
    try {
      await ref.read(authRepositoryProvider).signOut();
      ref.read(selectedTabProvider.notifier).setTab(AppTabIndex.home);
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(AuthErrorMapper.map(error))),
        );
    } finally {
      if (mounted) {
        setState(() {
          _isSigningOut = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex = ref.watch(selectedTabProvider);
    final statusColors = context.statusColors;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppSpacing.lg,
        title: Text(_tabTitles[selectedIndex]),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.lg),
            child: Tooltip(
              message: 'Sign out',
              child: Material(
                color: colorScheme.surface,
                shape: CircleBorder(
                  side: BorderSide(color: statusColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _isSigningOut ? null : _signOut,
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(
                      child: _isSigningOut
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              Icons.logout_rounded,
                              size: 20,
                              color: colorScheme.onSurface,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: selectedIndex,
        children: _pages,
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: statusColors.border),
          ),
        ),
        child: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: (index) {
            ref.read(selectedTabProvider.notifier).setTab(index);
          },
          destinations: const <NavigationDestination>[
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_today_outlined),
              selectedIcon: Icon(Icons.calendar_today_rounded),
              label: 'Schedule',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_rounded),
              selectedIcon: Icon(Icons.history_rounded),
              label: 'History',
            ),
          ],
        ),
      ),
    );
  }
}
