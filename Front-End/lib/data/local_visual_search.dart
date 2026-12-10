import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../models/product.dart';

class LocalVisualSearch {
  static const int _gridSize = 8;
  static final Map<String, Future<List<double>>> _assetSignatures = {};

  static Future<List<Product>> findSimilarProducts({
    required Uint8List imageBytes,
    required Iterable<Product> products,
    int limit = 8,
    AssetBundle? assetBundle,
  }) async {
    if (imageBytes.isEmpty) {
      throw ArgumentError.value(imageBytes, 'imageBytes', 'Foto kosong.');
    }
    if (limit < 1) {
      throw ArgumentError.value(limit, 'limit', 'Batas hasil harus positif.');
    }

    final querySignature = await _signature(imageBytes);
    final bundle = assetBundle ?? rootBundle;
    final scores = <({Product product, double score})>[];
    for (final product in products) {
      final future = _assetSignatures.putIfAbsent(
        product.imageAsset,
        () => _loadAssetSignature(bundle, product.imageAsset),
      );
      try {
        scores.add((
          product: product,
          score: _similarity(querySignature, await future),
        ));
      } on Exception {
        _assetSignatures.remove(product.imageAsset);
        rethrow;
      }
    }

    scores.sort((left, right) => right.score.compareTo(left.score));
    return scores.take(limit).map((match) => match.product).toList();
  }

  static Future<List<double>> _loadAssetSignature(
    AssetBundle assetBundle,
    String assetPath,
  ) async {
    final asset = await assetBundle.load(assetPath);
    final bytes = asset.buffer.asUint8List(
      asset.offsetInBytes,
      asset.lengthInBytes,
    );
    return _signature(bytes);
  }

  static Future<List<double>> _signature(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 32,
      targetHeight: 32,
    );
    try {
      final frame = await codec.getNextFrame();
      final image = frame.image;
      try {
        final byteData = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (byteData == null) {
          throw const FormatException('Foto tidak dapat dibaca.');
        }

        final pixels = byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        );
        final features = <double>[];
        for (var gridY = 0; gridY < _gridSize; gridY++) {
          final top = gridY * image.height ~/ _gridSize;
          final bottom = (gridY + 1) * image.height ~/ _gridSize;
          for (var gridX = 0; gridX < _gridSize; gridX++) {
            final left = gridX * image.width ~/ _gridSize;
            final right = (gridX + 1) * image.width ~/ _gridSize;
            var red = 0;
            var green = 0;
            var blue = 0;
            var pixelCount = 0;
            for (var y = top; y < bottom; y++) {
              for (var x = left; x < right; x++) {
                final offset = (y * image.width + x) * 4;
                red += pixels[offset];
                green += pixels[offset + 1];
                blue += pixels[offset + 2];
                pixelCount++;
              }
            }
            if (pixelCount == 0) {
              throw const FormatException('Ukuran foto tidak valid.');
            }
            features
              ..add(red / pixelCount / 255)
              ..add(green / pixelCount / 255)
              ..add(blue / pixelCount / 255);
          }
        }
        return features;
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  static double _similarity(List<double> first, List<double> second) {
    if (first.length != second.length || first.isEmpty) {
      throw const FormatException('Data pencarian foto tidak sesuai.');
    }
    var difference = 0.0;
    for (var index = 0; index < first.length; index++) {
      difference += (first[index] - second[index]).abs();
    }
    return 1 - difference / first.length;
  }
}
