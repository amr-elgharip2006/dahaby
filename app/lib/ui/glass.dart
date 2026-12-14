import 'dart:ui';

import 'package:flutter/material.dart';

import 'theme.dart';

/// A "liquid glass" surface: the content behind it is blurred and brightened,
/// with a soft tint, a light rim on the top edge and a deep shadow, so it
/// reads as a pane of glass floating over the page.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.radius = 28,
    this.blur = 28,
    this.tint,
    this.padding = EdgeInsets.zero,
    this.shadow = true,
  });

  final Widget child;
  final double radius;
  final double blur;

  /// Tints the glass, for example gold for the selected tab.
  final Color? tint;
  final EdgeInsetsGeometry padding;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shape = BorderRadius.circular(radius);
    final base = tint ?? (dark ? Colors.white : Colors.white);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.45 : 0.14),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: CustomPaint(
            foregroundPainter: _RimPainter(radius: radius, dark: dark),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: shape,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: dark
                      ? [
                          base.withValues(alpha: tint == null ? 0.10 : 0.26),
                          base.withValues(alpha: tint == null ? 0.03 : 0.12),
                        ]
                      : [
                          base.withValues(alpha: tint == null ? 0.42 : 0.30),
                          base.withValues(alpha: tint == null ? 0.20 : 0.16),
                        ],
                ),
              ),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// The thin bright edge that makes glass look like glass: strong on top,
/// fading down the sides.
class _RimPainter extends CustomPainter {
  _RimPainter({required this.radius, required this.dark});

  final double radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.6),
      Radius.circular(radius),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: dark ? 0.38 : 0.95),
          Colors.white.withValues(alpha: dark ? 0.06 : 0.35),
          Colors.white.withValues(alpha: dark ? 0.14 : 0.6),
        ],
        stops: const [0, 0.55, 1],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_RimPainter old) =>
      old.radius != radius || old.dark != dark;
}

/// One tab of [GlassTabBar].
class GlassTab {
  const GlassTab(this.icon, this.selectedIcon, this.label);
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// The floating bottom bar: a pill of glass with a gold glass lens that
/// slides to the selected tab.
class GlassTabBar extends StatelessWidget {
  const GlassTabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onSelect,
  });

  final List<GlassTab> tabs;
  final int index;
  final ValueChanged<int> onSelect;

  static const height = 68.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final selectedColor = dark
        ? const Color(0xFFF6DC8C)
        : const Color(0xFF8A6208);
    final n = tabs.length;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: LiquidGlass(
          radius: height / 2,
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                // The lens behind the selected tab.
                AnimatedAlign(
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutBack,
                  alignment: AlignmentDirectional(
                    n == 1 ? 0 : -1 + 2 * index / (n - 1),
                    0,
                  ),
                  child: FractionallySizedBox(
                    widthFactor: 1 / n,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: LiquidGlass(
                        radius: (height - 12) / 2,
                        blur: 6,
                        tint: Brand.gold,
                        shadow: false,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < n; i++)
                      Expanded(
                        child: Semantics(
                          selected: i == index,
                          button: true,
                          label: tabs[i].label,
                          excludeSemantics: true,
                          child: InkResponse(
                            key: Key('tab-$i'),
                            onTap: () => onSelect(i),
                            radius: 34,
                            child: _TabFace(
                              tab: tabs[i],
                              selected: i == index,
                              selectedColor: selectedColor,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabFace extends StatelessWidget {
  const _TabFace({
    super.key,
    required this.tab,
    required this.selected,
    required this.selectedColor,
    required this.color,
  });

  final GlassTab tab;
  final bool selected;
  final Color selectedColor;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = selected ? selectedColor : color;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedScale(
          scale: selected ? 1.12 : 1,
          duration: const Duration(milliseconds: 250),
          child: Icon(
            selected ? tab.selectedIcon : tab.icon,
            color: c,
            size: 22,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          tab.label,
          maxLines: 1,
          overflow: TextOverflow.fade,
          softWrap: false,
          style: TextStyle(
            color: c,
            fontSize: 11,
            height: 1.1,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
