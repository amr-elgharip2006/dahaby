import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

import 'asset_screen.dart';
import 'calculator_screen.dart';
import 'converter_screen.dart';
import 'glass.dart';
import 'l10n.dart';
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

  List<GlassTab> _tabs(BuildContext context) => [
    GlassTab(
      LucideIcons.chartCandlestick,
      LucideIcons600.chartCandlestick,
      context.t('السوق', 'Market'),
    ),
    GlassTab(
      LucideIcons.chartSpline,
      LucideIcons600.chartSpline,
      context.t('الرسم', 'Charts'),
    ),
    GlassTab(
      LucideIcons.arrowLeftRight,
      LucideIcons600.arrowLeftRight,
      context.t('التحويل', 'Convert'),
    ),
    GlassTab(
      LucideIcons.wallet,
      LucideIcons600.wallet,
      context.t('محفظتي', 'Portfolio'),
    ),
    GlassTab(
      LucideIcons.calculator,
      LucideIcons600.calculator,
      context.t('الحاسبة', 'Calculator'),
    ),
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
        tabs: _tabs(context),
        index: _tab,
        onSelect: (i) {
          if (i != _tab) HapticFeedback.selectionClick();
          setState(() => _tab = i);
        },
      ),
    );
  }
}
