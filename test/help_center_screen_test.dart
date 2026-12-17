import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tokokita/screens/help_center_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Help center opens the local support assistant', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: HelpCenterScreen(accountScope: 'buyer@example.test'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('help-start-chat')));
    await tester.pumpAndSettle();

    expect(find.text('Chat Admin'), findsOneWidget);
    expect(
      find.textContaining(
        'Asisten demo siap membantu. Pesan hanya tersimpan di perangkat.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
