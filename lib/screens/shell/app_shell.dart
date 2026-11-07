import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../state/settings_controller.dart';
import '../history/history_screen.dart';
import '../home/home_screen.dart';
import '../settings/settings_screen.dart';

/// The tabs of the [AppShell], in navigation-bar order.
enum ShellTab { measure, history, settings }

/// Lets screens inside the shell switch tabs, e.g. Home's "See all" opens History:
/// `AppShellScope.maybeOf(context)?.select(ShellTab.history)`.
class AppShellScope extends InheritedWidget {
  const AppShellScope({super.key, required this.current, required this.onSelect, required super.child});

  /// The visible tab.
  final ShellTab current;
  final ValueChanged<ShellTab> onSelect;

  void select(ShellTab tab) => onSelect(tab);

  /// The enclosing shell, or null when the screen is shown on its own.
  static AppShellScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppShellScope>();

  @override
  bool updateShouldNotify(AppShellScope oldWidget) => oldWidget.current != current || oldWidget.onSelect != onSelect;
}

/// Main navigation shell with Measure / History / Settings tabs. Tabs live in
/// an [IndexedStack] so each keeps its scroll position and state; hidden tabs
/// have their tickers paused. System back on another tab returns to Measure.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  /// Key of the tab stack (tests read its index).
  static const Key stackKey = ValueKey<String>('appShell.stack');

  /// Key of the navigation bar.
  static const Key navigationBarKey = ValueKey<String>('appShell.navigationBar');

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  ShellTab _tab = ShellTab.measure;

  static const List<Widget> _pages = <Widget>[HomeScreen(), HistoryScreen(), SettingsScreen()];

  void _select(ShellTab tab) {
    if (tab == _tab) return;
    if (context.read<SettingsController>().settings.hapticsEnabled) {
      unawaited(HapticFeedback.selectionClick());
    }
    setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tab == ShellTab.measure,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _select(ShellTab.measure);
      },
      child: AppShellScope(
        current: _tab,
        onSelect: _select,
        child: Scaffold(
          body: IndexedStack(
            key: AppShell.stackKey,
            index: _tab.index,
            children: <Widget>[
              for (final ShellTab tab in ShellTab.values) TickerMode(enabled: tab == _tab, child: _pages[tab.index]),
            ],
          ),
          bottomNavigationBar: _ShellNavigationBar(current: _tab, onSelect: _select),
        ),
      ),
    );
  }
}

class _ShellNavigationBar extends StatelessWidget {
  const _ShellNavigationBar({required this.current, required this.onSelect});

  final ShellTab current;
  final ValueChanged<ShellTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final int count = ShellTab.values.length;
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    final int slot = rtl ? count - 1 - current.index : current.index;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[AppColors.surface, Color(0xFF0B0F14)],
        ),
        border: Border(top: BorderSide(color: AppColors.outline)),
      ),
      child: Stack(
        children: <Widget>[
          NavigationBar(
            key: AppShell.navigationBarKey,
            backgroundColor: Colors.transparent,
            selectedIndex: current.index,
            onDestinationSelected: (int i) => onSelect(ShellTab.values[i]),
            animationDuration: AppMotion.slow,
            destinations: <NavigationDestination>[
              NavigationDestination(
                icon: const Icon(Icons.speed_outlined),
                selectedIcon: const Icon(Icons.speed),
                label: l10n.measure,
              ),
              NavigationDestination(
                icon: const Icon(Icons.history_outlined),
                selectedIcon: const Icon(Icons.history),
                label: l10n.history,
              ),
              NavigationDestination(
                icon: const Icon(Icons.settings_outlined),
                selectedIcon: const Icon(Icons.settings),
                label: l10n.settings,
              ),
            ],
          ),
          // A short volt bar on the top edge that glides to the selected tab.
          Positioned.fill(
            bottom: null,
            child: IgnorePointer(
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  const double width = 28;
                  final double centre = constraints.maxWidth * (slot + 0.5) / count;
                  return SizedBox(
                    height: 3,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        AnimatedPositioned(
                          duration: AppMotion.slow,
                          curve: AppMotion.emphasized,
                          left: centre - width / 2,
                          top: 0,
                          width: width,
                          height: 3,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.accent,
                              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(3)),
                              boxShadow: <BoxShadow>[
                                BoxShadow(color: AppColors.accent.withValues(alpha: 0.55), blurRadius: 10),
                              ],
                            ),
                          ),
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
    );
  }
}
