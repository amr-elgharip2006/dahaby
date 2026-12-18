import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

import 'asset_screen.dart';
import 'calculator_screen.dart';
import 'market_screen.dart';
import 'portfolio_screen.dart';

/// The four tabs: market, chart, portfolio, calculator. The assistant is not
/// a tab; it floats above every page (see AssistantBubble).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  static const _tabs = [
    (LucideIcons.chartCandlestick, LucideIcons600.chartCandlestick, 'السوق'),
    (LucideIcons.chartSpline, LucideIcons600.chartSpline, 'الرسم'),
    (LucideIcons.wallet, LucideIcons600.wallet, 'محفظتي'),
    (LucideIcons.calculator, LucideIcons600.calculator, 'الحاسبة'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: const [
          MarketScreen(),
          ChartScreen(),
          PortfolioScreen(),
          CalculatorScreen(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            for (final (icon, selected, label) in _tabs)
              NavigationDestination(
                icon: Icon(icon),
                selectedIcon: Icon(selected),
                label: label,
              ),
          ],
        ),
      ),
    );
  }
}
