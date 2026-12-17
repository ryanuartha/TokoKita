import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tokokita/data/local_visual_search.dart';
import 'package:tokokita/data/product_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Ranks an identical catalog photo as the closest local match', () async {
    final target = products.first;
    final other = products.last;
    final asset = await rootBundle.load(target.imageAsset);
    final bytes = asset.buffer.asUint8List(
      asset.offsetInBytes,
      asset.lengthInBytes,
    );

    final matches = await LocalVisualSearch.findSimilarProducts(
      imageBytes: bytes,
      products: [other, target],
      limit: 2,
    );

    expect(matches.map((product) => product.id).first, target.id);
  });

  test('Rejects an empty photo and a non-positive result limit', () async {
    await expectLater(
      LocalVisualSearch.findSimilarProducts(
        imageBytes: Uint8List(0),
        products: products,
      ),
      throwsArgumentError,
    );
    await expectLater(
      LocalVisualSearch.findSimilarProducts(
        imageBytes: Uint8List.fromList([1]),
        products: products,
        limit: 0,
      ),
      throwsArgumentError,
    );
  });
}
