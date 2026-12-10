import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_client.dart';

class SupabaseProfileAvatarStore {
  static const _bucketName = 'user-avatars';

  static Future<String> upload(File image) async {
    final user = _requireUser();
    final avatarPath = '${user.id}/avatar.jpg';
    await supabaseClient.storage
        .from(_bucketName)
        .upload(
          avatarPath,
          image,
          fileOptions: const FileOptions(
            cacheControl: '3600',
            contentType: 'image/jpeg',
            upsert: true,
          ),
        );
    final updatedProfiles = await supabaseClient
        .from('profiles')
        .update({'avatar_path': avatarPath})
        .eq('id', user.id)
        .select('id');
    if (updatedProfiles.isEmpty) {
      throw Exception('Profil Supabase tidak ditemukan.');
    }
    return avatarPath;
  }

  static Future<String> signedUrl(String path) async {
    final user = _requireUser();
    if (path != '${user.id}/avatar.jpg') {
      throw Exception('Foto profil bukan milik akun ini.');
    }
    return supabaseClient.storage
        .from(_bucketName)
        .createSignedUrl(path, 60 * 60 * 24);
  }

  static Future<void> remove(String? path) async {
    final user = _requireUser();
    if (path != null && path.isNotEmpty && path != '${user.id}/avatar.jpg') {
      throw Exception('Foto profil bukan milik akun ini.');
    }
    if (path != null && path.isNotEmpty) {
      await supabaseClient.storage.from(_bucketName).remove([path]);
    }
    final updatedProfiles = await supabaseClient
        .from('profiles')
        .update({'avatar_path': null})
        .eq('id', user.id)
        .select('id');
    if (updatedProfiles.isEmpty) {
      throw Exception('Profil Supabase tidak ditemukan.');
    }
  }

  static User _requireUser() {
    final user = supabaseClient.auth.currentUser;
    if (user == null) throw StateError('Masuk ke akun terlebih dahulu.');
    return user;
  }
}
