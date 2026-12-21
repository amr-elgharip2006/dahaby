import 'package:dahaby/ui/glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _bar(TextDirection direction, ValueChanged<int> onSelect) => MaterialApp(
  home: Directionality(
    textDirection: direction,
    child: Scaffold(
      bottomNavigationBar: GlassTabBar(
        tabs: const [
          GlassTab(Icons.home, Icons.home, 'A'),
          GlassTab(Icons.star, Icons.star, 'B'),
          GlassTab(Icons.list, Icons.list, 'C'),
          GlassTab(Icons.person, Icons.person, 'D'),
        ],
        index: 0,
        onSelect: onSelect,
      ),
    ),
  ),
);

void main() {
  testWidgets('dragging the pill selects the tab where it is let go', (
    tester,
  ) async {
    int? picked;
    await tester.pumpWidget(_bar(TextDirection.ltr, (i) => picked = i));
    await tester.drag(
      find.byKey(const Key('tab-0')),
      tester.getCenter(find.byKey(const Key('tab-2'))) -
          tester.getCenter(find.byKey(const Key('tab-0'))),
    );
    await tester.pumpAndSettle();
    expect(picked, 2);
  });

  testWidgets('dragging works right to left in Arabic', (tester) async {
    int? picked;
    await tester.pumpWidget(_bar(TextDirection.rtl, (i) => picked = i));
    await tester.drag(
      find.byKey(const Key('tab-0')),
      tester.getCenter(find.byKey(const Key('tab-3'))) -
          tester.getCenter(find.byKey(const Key('tab-0'))),
    );
    await tester.pumpAndSettle();
    expect(picked, 3);
  });

  testWidgets('a tap still selects a tab', (tester) async {
    int? picked;
    await tester.pumpWidget(_bar(TextDirection.ltr, (i) => picked = i));
    await tester.tap(find.byKey(const Key('tab-1')));
    expect(picked, 1);
  });
}
