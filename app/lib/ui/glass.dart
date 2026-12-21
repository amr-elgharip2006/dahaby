import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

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

class GlassTab {
  const GlassTab(this.icon, this.selectedIcon, this.label);
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class GlassTabBar extends StatefulWidget {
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
  State<GlassTabBar> createState() => _GlassTabBarState();
}

class _GlassTabBarState extends State<GlassTabBar> {
  double? _drag;

  int get _n => widget.tabs.length;

  double _positionAt(double dx, double width) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final x = rtl ? width - dx : dx;
    return (x / (width / _n) - 0.5).clamp(0, _n - 1).toDouble();
  }

  void _move(double dx, double width) {
    final next = _positionAt(dx, width);
    if (_drag != null && next.round() != _drag!.round()) {
      HapticFeedback.selectionClick();
    }
    setState(() => _drag = next);
  }

  void _release() {
    final drag = _drag;
    if (drag == null) return;
    setState(() => _drag = null);
    widget.onSelect(drag.round());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final selectedColor = dark
        ? const Color(0xFFF6DC8C)
        : const Color(0xFF8A6208);
    final n = _n;
    final dragging = _drag != null;
    final position = _drag ?? widget.index.toDouble();
    final active = position.round();
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: LiquidGlass(
          radius: GlassTabBar.height / 2,
          child: SizedBox(
            height: GlassTabBar.height,
            child: LayoutBuilder(
              builder: (context, box) => GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (d) =>
                    _move(d.localPosition.dx, box.maxWidth),
                onHorizontalDragUpdate: (d) =>
                    _move(d.localPosition.dx, box.maxWidth),
                onHorizontalDragEnd: (_) => _release(),
                onHorizontalDragCancel: _release,
                child: Stack(
                  children: [
                    AnimatedAlign(
                      duration: dragging
                          ? Duration.zero
                          : const Duration(milliseconds: 420),
                      curve: Curves.easeOutBack,
                      alignment: AlignmentDirectional(
                        n == 1 ? 0 : -1 + 2 * position / (n - 1),
                        0,
                      ),
                      child: FractionallySizedBox(
                        widthFactor: 1 / n,
                        child: AnimatedScale(
                          scale: dragging ? 1.12 : 1,
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOut,
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: LiquidGlass(
                              radius: (GlassTabBar.height - 12) / 2,
                              blur: 6,
                              tint: Brand.gold,
                              shadow: dragging,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < n; i++)
                          Expanded(
                            child: Semantics(
                              selected: i == widget.index,
                              button: true,
                              label: widget.tabs[i].label,
                              excludeSemantics: true,
                              child: InkResponse(
                                key: Key('tab-$i'),
                                onTap: () => widget.onSelect(i),
                                radius: 34,
                                child: _TabFace(
                                  tab: widget.tabs[i],
                                  selected: i == active,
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
