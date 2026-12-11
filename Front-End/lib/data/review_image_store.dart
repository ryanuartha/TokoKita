import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_client.dart';

class ReviewImageStore {
  ReviewImageStore._();

  static const _bucket = 'review-images';
  static const _maxImages = 3;

  static Future<List<String>> upload({
    required String reviewId,
    required List<String> localPaths,
  }) async {
    if (localPaths.length > _maxImages) {
      throw ArgumentError('Maksimal 3 foto ulasan.');
    }
    final user = supabaseClient.auth.currentUser;
    if (user == null) throw StateError('Masuk ke akun terlebih dahulu.');

    final uploadedPaths = <String>[];
    try {
      for (var index = 0; index < localPaths.length; index++) {
        final file = File(localPaths[index]);
        final extension = file.path.split('.').last.toLowerCase();
        if (!{'jpg', 'jpeg', 'png', 'webp'}.contains(extension)) {
          throw ArgumentError('Format foto ulasan tidak didukung.');
        }
        final path = '${user.id}/$reviewId/${index + 1}.$extension';
        await supabaseClient.storage
            .from(_bucket)
            .upload(
              path,
              file,
              fileOptions: FileOptions(
                cacheControl: '3600',
                contentType: 'image/$extension',
                upsert: false,
              ),
            );
        uploadedPaths.add(path);
      }
      return uploadedPaths;
    } catch (_) {
      if (uploadedPaths.isNotEmpty) {
        await supabaseClient.storage.from(_bucket).remove(uploadedPaths);
      }
      rethrow;
    }
  }

  static Future<void> remove(List<String> paths) async {
    if (paths.isEmpty) return;
    await supabaseClient.storage.from(_bucket).remove(paths);
  }

  static String publicUrl(String path) =>
      supabaseClient.storage.from(_bucket).getPublicUrl(path);
}
