import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'common.dart';
import 'theme.dart';

/// One entry on the ticker: a name, a price and today's move.
class TickerItem {
  const TickerItem(this.label, this.value, {this.pct, this.unit = ''});

  final String label;
  final double? value;
  final double? pct;
  final String unit;
}

/// A dark strip of prices that scrolls by on its own, like the board at the
/// stock exchange. Stops moving when the system asks for no animations.
class TickerTape extends StatefulWidget {
  const TickerTape({super.key, required this.items, this.speed = 34});

  final List<TickerItem> items;

  /// Pixels per second.
  final double speed;

  @override
  State<TickerTape> createState() => _TickerTapeState();
}

class _TickerTapeState extends State<TickerTape>
    with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _dragging = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate = !MediaQuery.disableAnimationsOf(context);
    if (animate && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!animate && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (_dragging || !_scroll.hasClients || widget.items.isEmpty) return;
    // Wait until the list has been laid out once.
    if (!_scroll.position.hasContentDimensions) return;
    _scroll.jumpTo(_scroll.offset + widget.speed * dt);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = MarketColors.of(context);
    final items = widget.items;
    return Container(
      height: 40,
      color: colors.panel,
      child: items.isEmpty
          ? null
          : NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n is ScrollStartNotification && n.dragDetails != null) {
                  _dragging = true;
                } else if (n is ScrollEndNotification) {
                  _dragging = false;
                }
                return false;
              },
              child: ListView.builder(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                itemBuilder: (context, i) =>
                    _Entry(items[i % items.length], colors),
              ),
            ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry(this.item, this.colors, {super.key});

  final TickerItem item;
  final MarketColors colors;

  @override
  Widget build(BuildContext context) {
    final p = item.pct;
    final color = colors.forChange(p);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Text(
            item.label,
            style: const TextStyle(
              color: Color(0xFFB9C2D3),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${price(item.value)}${item.unit}',
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFeatures: tabular,
            ),
          ),
          if (p != null) ...[
            const SizedBox(width: 6),
            Icon(
              p > 0
                  ? Icons.arrow_drop_up_rounded
                  : p < 0
                  ? Icons.arrow_drop_down_rounded
                  : Icons.remove_rounded,
              color: color,
              size: 18,
            ),
            Text(
              signedPct(p),
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                fontFeatures: tabular,
              ),
            ),
          ],
          const SizedBox(width: 14),
          Container(width: 1, height: 16, color: const Color(0xFF2A3346)),
        ],
      ),
    );
  }
}
