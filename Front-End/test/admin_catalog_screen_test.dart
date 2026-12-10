import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tokokita/screens/admin_catalog_screen.dart';

void main() {
  testWidgets('catalog management requires an authenticated admin', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AdminCatalogScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Kelola Katalog'), findsOneWidget);
    expect(
      find.text('Masuk ke akun admin untuk mengelola katalog.'),
      findsOneWidget,
    );
    expect(find.text('Coba lagi'), findsOneWidget);
  });
}
