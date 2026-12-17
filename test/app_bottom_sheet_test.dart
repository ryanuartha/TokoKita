import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tokokita/widgets/app_bottom_sheet.dart';

void main() {
  testWidgets(
    'Bottom sheets respect the height limit and system navigation inset',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewPadding);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showAppBottomSheet<void>(
                    context: context,
                    builder: (_) => Container(
                      key: const ValueKey('oversized-sheet-content'),
                      height: 1200,
                    ),
                  ),
                  child: const Text('Open sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open sheet'));
      await tester.pumpAndSettle();

      final contentRect = tester.getRect(
        find.byKey(const ValueKey('oversized-sheet-content')),
      );
      expect(contentRect.height, lessThanOrEqualTo(0.88 * 752 + 1));
      expect(contentRect.bottom, lessThanOrEqualTo(776));
    },
  );

  testWidgets('Bottom sheets stay centered and bounded on wide screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showAppBottomSheet<void>(
                  context: context,
                  builder: (_) => Container(
                    key: const ValueKey('wide-sheet-content'),
                    height: 300,
                  ),
                ),
                child: const Text('Open sheet'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open sheet'));
    await tester.pumpAndSettle();

    final sheetRect = tester.getRect(
      find.byKey(const ValueKey('wide-sheet-content')),
    );
    expect(sheetRect.width, 720);
    expect(sheetRect.left, (1280 - 720) / 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bottom sheets fit a short narrow landscape viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showAppBottomSheet<void>(
                  context: context,
                  builder: (_) => Container(
                    key: const ValueKey('landscape-sheet-content'),
                    height: 900,
                  ),
                ),
                child: const Text('Open sheet'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open sheet'));
    await tester.pumpAndSettle();

    final sheetRect = tester.getRect(
      find.byKey(const ValueKey('landscape-sheet-content')),
    );
    expect(sheetRect.width, lessThanOrEqualTo(720));
    expect(sheetRect.height, lessThanOrEqualTo(0.88 * 360 + 1));
    expect(sheetRect.left, greaterThanOrEqualTo(0));
    expect(sheetRect.right, lessThanOrEqualTo(800));
    expect(tester.takeException(), isNull);
  });
}
