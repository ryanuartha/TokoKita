import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tokokita/main.dart' as app;
import 'package:tokokita/theme/app_colors.dart';

void main() {
  testWidgets('Supabase setup instructions have readable foreground colors', (
    tester,
  ) async {
    await tester.pumpWidget(const app.SupabaseSetupApp());

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AppColors.lightBackground);

    final instructions = tester.widget<Text>(
      find.text(
        'Berikan publishable key Supabase saat menjalankan aplikasi. Jangan gunakan service_role key di aplikasi.',
      ),
    );
    expect(instructions.style?.color, AppColors.lightTextPrimary);

    final command = tester.widget<SelectableText>(find.byType(SelectableText));
    expect(
      command.data,
      'flutter run --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...',
    );
    expect(command.style?.color, AppColors.lightTextPrimary);
  });
}
