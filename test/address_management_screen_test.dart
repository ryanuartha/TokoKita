import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tokokita/screens/address_management_screen.dart';
import 'package:tokokita/theme/app_colors.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('A new primary address notifies the dashboard', (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Map<String, String>? selectedAddress;
    await tester.pumpWidget(
      MaterialApp(
        home: AddressManagementScreen(
          locationPicker: (_, _) async => const LatLng(-6.2, 106.8),
          onPrimaryAddressChanged: (address) => selectedAddress = address,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Belum ada alamat tersimpan.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('address-add-cta')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<BottomSheet>(find.byType(BottomSheet))
          .last
          .backgroundColor,
      AppColors.cardSurface,
    );
    expect(
      tester.widget<Text>(find.text('Tambah Alamat Baru').last).style?.color,
      AppColors.textPrimary,
    );
    final locationPickerCta = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('address-location-picker-cta')),
    );
    expect(
      locationPickerCta.style!.foregroundColor!.resolve({}),
      AppColors.primaryText,
    );
    await tester.enterText(
      find.byKey(const ValueKey('address-label-field')),
      'Rumah',
    );
    await tester.enterText(
      find.byKey(const ValueKey('address-name-field')),
      'Nama Pembeli',
    );
    await tester.enterText(
      find.byKey(const ValueKey('address-phone-field')),
      '+62 812 3456 7890',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('address-location-picker-cta')),
    );
    await tester.tap(find.byKey(const ValueKey('address-location-picker-cta')));
    await tester.pumpAndSettle();
    expect(find.text('Titik lokasi sudah dipilih.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('address-detail-field')),
      'Jalan Contoh No. 8, Jakarta Selatan 12345',
    );
    tester.testTextInput.hide();
    await tester.ensureVisible(find.byKey(const ValueKey('address-save-cta')));
    await tester.tap(find.byKey(const ValueKey('address-save-cta')));
    await tester.pumpAndSettle();

    expect(
      selectedAddress?['address'],
      'Jalan Contoh No. 8, Jakarta Selatan 12345',
    );
    expect(selectedAddress?['latitude'], '-6.200000');
    expect(selectedAddress?['longitude'], '106.800000');
    final prefs = await SharedPreferences.getInstance();
    final storedAddresses =
        jsonDecode(prefs.getString('shipping_addresses_v1_default')!) as List;
    expect(storedAddresses.single['latitude'], '-6.200000');
    expect(storedAddresses.single['longitude'], '106.800000');
  });

  testWidgets('A valid address is saved for the same local account', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: AddressManagementScreen(userScope: 'buyer@example.test'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('address-add-cta')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('address-label-field')),
      'Apartemen',
    );
    await tester.enterText(
      find.byKey(const ValueKey('address-name-field')),
      'Nama Pembeli',
    );
    await tester.enterText(
      find.byKey(const ValueKey('address-phone-field')),
      '+62 812 3456 7890',
    );
    await tester.enterText(
      find.byKey(const ValueKey('address-detail-field')),
      'Jalan Contoh No. 8, Jakarta 12345',
    );
    tester.testTextInput.hide();
    await tester.ensureVisible(find.byKey(const ValueKey('address-save-cta')));
    await tester.tap(find.byKey(const ValueKey('address-save-cta')));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('shipping_addresses_v1_buyer%40example.test'),
      isNotNull,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: AddressManagementScreen(userScope: 'buyer@example.test'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Apartemen'), findsOneWidget);
    expect(find.textContaining('Nama Pembeli'), findsOneWidget);
    expect(find.textContaining('+62 812 3456 7890'), findsOneWidget);
    expect(find.text('Jalan Contoh No. 8, Jakarta 12345'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Address content is bounded wide and scrollable when short', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpWidget(const MaterialApp(home: AddressManagementScreen()));
    await tester.pumpAndSettle();
    final emptyState = tester.getRect(
      find.byKey(const ValueKey('address-empty-state')),
    );
    expect(emptyState.width, lessThanOrEqualTo(960));
    expect(emptyState.center.dx, 640);
    await tester.tap(find.byKey(const ValueKey('address-add-cta')));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const ValueKey('address-label-field'))).width,
      lessThanOrEqualTo(960),
    );
    expect(tester.takeException(), isNull);
    Navigator.of(tester.element(find.byKey(const ValueKey('address-save-cta'))))
        .pop();
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(320, 360);
    await tester.pumpWidget(const MaterialApp(home: AddressManagementScreen()));
    await tester.pumpAndSettle();
    final addAddressCta = find.byKey(const ValueKey('address-add-cta'));
    await tester.ensureVisible(addAddressCta);
    await tester.tap(addAddressCta);
    await tester.pumpAndSettle();
    final saveCta = find.byKey(const ValueKey('address-save-cta'));
    await tester.ensureVisible(saveCta);
    expect(tester.getRect(saveCta).bottom, lessThanOrEqualTo(360));
    expect(tester.takeException(), isNull);
  });

  testWidgets('An invalid phone number blocks saving the address', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AddressManagementScreen(userScope: 'buyer@example.test'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('address-add-cta')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('address-label-field')),
      'Apartemen',
    );
    await tester.enterText(
      find.byKey(const ValueKey('address-name-field')),
      'Nama Pembeli',
    );
    await tester.enterText(
      find.byKey(const ValueKey('address-phone-field')),
      '1234',
    );
    await tester.enterText(
      find.byKey(const ValueKey('address-detail-field')),
      'Jalan Contoh No. 8, Jakarta 12345',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('address-save-cta')));
    await tester.tap(find.byKey(const ValueKey('address-save-cta')));
    await tester.pumpAndSettle();

    expect(
      find.text('Masukkan nomor telepon yang valid (9–15 digit).'),
      findsOneWidget,
    );
    expect(find.text('Apartemen'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('shipping_addresses_v1_buyer%40example.test'),
      isNull,
    );
  });
}
