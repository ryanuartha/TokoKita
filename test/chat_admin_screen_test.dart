import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tokokita/screens/chat_admin_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Customer sends a message and admin replies in the app', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ChatAdminScreen(accountScope: 'buyer@example.test'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('chat-message-input')),
      'Apakah produk ini tersedia?',
    );
    await tester.tap(find.byKey(const ValueKey('chat-send-button')));
    await tester.pumpAndSettle();

    expect(find.text('Apakah produk ini tersedia?'), findsOneWidget);
    expect(
      find.textContaining(
        'Katalog dan stok yang tampil di mode demo hanya contoh.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Buka pesan masuk'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('admin-chat-thread-buyer%40example.test')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Apakah produk ini tersedia?'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('chat-message-input')),
      'Tersedia, silakan cek katalog kami.',
    );
    await tester.tap(find.byKey(const ValueKey('chat-send-button')));
    await tester.pumpAndSettle();

    expect(find.text('Tersedia, silakan cek katalog kami.'), findsOneWidget);
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(find.text('Tersedia, silakan cek katalog kami.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Admin inbox has an explicit local empty state', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AdminChatInboxScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada pesan pelanggan.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Chat adapts to narrow landscape and tablet widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in [const Size(320, 360), const Size(1280, 360)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: ChatAdminScreen(
            accountScope: 'responsive-${size.width}@example.test',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'initial layout at $size');

      await tester.enterText(
        find.byKey(const ValueKey('chat-message-input')),
        'Pesan responsif',
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'input layout at $size');
      await tester.tap(find.byKey(const ValueKey('chat-send-button')));
      await tester.pumpAndSettle();

      final messageListRect = tester.getRect(
        find.byKey(const ValueKey('chat-message-list')),
      );
      expect(messageListRect.width, size.width > 960 ? 960 : size.width);
      final inputRect = tester.getRect(
        find.byKey(const ValueKey('chat-message-input')),
      );
      expect(inputRect.left, greaterThanOrEqualTo(0));
      expect(inputRect.right, lessThanOrEqualTo(size.width));
      expect(tester.takeException(), isNull, reason: 'sent message at $size');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
