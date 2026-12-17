import 'dart:convert';

import 'package:flutter/foundation.dart';

@immutable
class CartLine {
  const CartLine({required this.productId, this.size = '', this.color = ''});

  final String productId;
  final String size;
  final String color;

  String get key => jsonEncode([productId, size, color]);
  String get displayKey => size.isEmpty && color.isEmpty ? productId : key;

  Map<String, Object> toJson(int quantity) => {
    'productId': productId,
    'size': size,
    'color': color,
    'qty': quantity,
  };

  static CartLine? fromJson(Object? value) {
    if (value is! Map) return null;
    final productId = value['productId']?.toString() ?? value['id']?.toString();
    if (productId == null || productId.isEmpty) return null;
    String readVariant(String key, String selectedKey) {
      final currentValue = value[key]?.toString().trim() ?? '';
      return currentValue.isNotEmpty
          ? currentValue
          : value[selectedKey]?.toString().trim() ?? '';
    }

    return CartLine(
      productId: productId,
      size: readVariant('size', 'selected_size'),
      color: readVariant('color', 'selected_color'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CartLine &&
      other.productId == productId &&
      other.size == size &&
      other.color == color;

  @override
  int get hashCode => Object.hash(productId, size, color);
}
