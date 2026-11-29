import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

import 'asset_screen.dart';
import 'calculator_screen.dart';
import 'converter_screen.dart';
import 'glass.dart';
import 'market_screen.dart';
import 'portfolio_screen.dart';

/// The five tabs under a floating glass bar: market, chart, converter,
/// portfolio, calculator. The assistant is not a tab; it floats above every
/// page (see AssistantBubble).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  static const _tabs = [
    GlassTab(
      LucideIcons.chartCandlestick,
      LucideIcons600.chartCandlestick,
      'السوق',
    ),
    GlassTab(LucideIcons.chartSpline, LucideIcons600.chartSpline, 'الرسم'),
    GlassTab(
      LucideIcons.arrowLeftRight,
      LucideIcons600.arrowLeftRight,
      'التحويل',
    ),
    GlassTab(LucideIcons.wallet, LucideIcons600.wallet, 'محفظتي'),
    GlassTab(LucideIcons.calculator, LucideIcons600.calculator, 'الحاسبة'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Pages scroll under the glass bar.
      extendBody: true,
      body: IndexedStack(
        index: _tab,
        children: const [
          MarketScreen(),
          ChartScreen(),
          ConverterScreen(),
          PortfolioScreen(),
          CalculatorScreen(),
        ],
      ),
      bottomNavigationBar: GlassTabBar(
        tabs: _tabs,
        index: _tab,
        onSelect: (i) => setState(() => _tab = i),
      ),
    );
  }
}
