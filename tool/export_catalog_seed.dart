import 'dart:io';

import 'package:tokokita/data/product_data.dart';

const storageImageBaseUrl =
    'https://rqvsmcxykcmwzepaumzu.supabase.co/storage/v1/object/public/product-images/seed';

String quote(String value) => "'${value.replaceAll("'", "''")}'";

String storageImageUrl(String assetPath) {
  const assetPrefix = 'assets/images/';
  if (!assetPath.startsWith(assetPrefix)) {
    throw ArgumentError.value(assetPath, 'assetPath', 'Unexpected image path');
  }
  return '$storageImageBaseUrl/${assetPath.substring(assetPrefix.length)}';
}

String textArray(List<String> values) {
  if (values.isEmpty) return "'{}'::text[]";
  return "array[${values.map(quote).join(', ')}]::text[]";
}

void main() {
  stdout.writeln('''
insert into public.products (
  id, name, category, image_path, description, detail_description,
  price, original_price, rating, review_count, sold_count, stock, badge,
  available_sizes, available_colors, is_active
) values''');

  for (var index = 0; index < products.length; index++) {
    final product = products[index];
    final originalPrice = product.originalPrice?.toString() ?? 'null';
    final badge = product.badge == null ? 'null' : quote(product.badge!);
    final comma = index == products.length - 1 ? ';' : ',';
    stdout.writeln('''(
  ${quote(product.id)},
  ${quote(product.name)},
  ${quote(product.category)},
  ${quote(storageImageUrl(product.imageAsset))},
  ${quote(product.description)},
  ${quote(product.detailDescription)},
  ${product.price},
  $originalPrice,
  ${product.rating},
  ${product.reviewCount},
  ${product.soldCount},
  ${product.initialStock},
  $badge,
  ${textArray(product.availableSizes)},
  ${textArray(product.availableColors)},
  true
)$comma''');
  }
}
