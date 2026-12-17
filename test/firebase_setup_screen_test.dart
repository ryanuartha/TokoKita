import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tokokita/main.dart' as app;
import 'package:tokokita/theme/app_colors.dart';

void main() {
  testWidgets('Firebase setup has readable foreground colors', (tester) async {
    await tester.pumpWidget(const app.FirebaseSetupApp());

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AppColors.lightBackground);

    final instructions = tester.widget<Text>(
      find.text(
        'Tambahkan konfigurasi Firebase Android ke android/app/google-services.json, lalu jalankan ulang aplikasi.',
      ),
    );
    expect(instructions.style?.color, AppColors.lightTextPrimary);

    final command = tester.widget<SelectableText>(find.byType(SelectableText));
    expect(command.data, 'flutter run');
    expect(command.style?.color, AppColors.lightTextPrimary);
  });
}
