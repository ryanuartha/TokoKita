import 'package:flutter_test/flutter_test.dart';
import 'package:tokokita/data/product_link.dart';

void main() {
  test('product links accept only a valid single product ID', () {
    expect(
      ProductLink.productIdFromUri(
        Uri.parse('id.tokokita.app://product/EL-001'),
      ),
      'EL-001',
    );
    expect(
      ProductLink.productIdFromUri(
        Uri.parse('id.tokokita.app://product/EL-001/extra'),
      ),
      isNull,
    );
    expect(
      ProductLink.productIdFromUri(
        Uri.parse('https://example.test/product/EL-001'),
      ),
      isNull,
    );
  });

  test('product app links are generated with the expected scheme', () {
    expect(
      ProductLink.appUri('EL-001').toString(),
      'id.tokokita.app://product/EL-001',
    );
    expect(() => ProductLink.appUri('bad id'), throwsArgumentError);
  });
}
