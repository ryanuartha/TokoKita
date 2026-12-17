import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tokokita/data/local_chat_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'Customer and admin messages persist in the correct conversation',
    () async {
      await LocalChatStore.sendMessage(
        'buyer@example.test',
        'Apakah barang tersedia?',
        fromAdmin: false,
      );
      await LocalChatStore.sendMessage(
        'buyer@example.test',
        'Ya, stok masih tersedia.',
        fromAdmin: true,
      );

      await LocalChatStore.load(forceReload: true);

      final messages = LocalChatStore.messagesFor('BUYER@example.test');
      expect(messages, hasLength(2));
      expect(messages.first['senderScope'], 'buyer@example.test');
      expect(messages.last['senderScope'], 'admin');
      expect(LocalChatStore.messagesFor('other@example.test'), isEmpty);
      expect(LocalChatStore.allConversations(), hasLength(1));
    },
  );

  test('Rejects empty, oversized, and orphaned admin messages', () async {
    await expectLater(
      LocalChatStore.sendMessage('buyer@example.test', '  ', fromAdmin: false),
      throwsArgumentError,
    );
    await expectLater(
      LocalChatStore.sendMessage(
        'buyer@example.test',
        List.filled(1001, 'x').join(),
        fromAdmin: false,
      ),
      throwsArgumentError,
    );
    await expectLater(
      LocalChatStore.sendMessage(
        'missing@example.test',
        'Balasan tanpa chat',
        fromAdmin: true,
      ),
      throwsStateError,
    );
  });
}
