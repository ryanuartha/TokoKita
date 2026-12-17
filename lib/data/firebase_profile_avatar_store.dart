import 'dart:io';

import 'firebase_client.dart';

class FirebaseProfileAvatarStore {
  static const _bucketName = 'user-avatars';

  static Future<String> upload(File image) async {
    final user = _requireUser();
    final avatarPath = '${user.id}/avatar.jpg';
    await firebaseClient.storage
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
    final updatedProfiles = await firebaseClient
        .from('profiles')
        .update({'avatar_path': avatarPath})
        .eq('id', user.id)
        .select('id');
    if (updatedProfiles.isEmpty) {
      throw Exception('Profil Firebase tidak ditemukan.');
    }
    return avatarPath;
  }

  static Future<String> signedUrl(String path) async {
    final user = _requireUser();
    if (path != '${user.id}/avatar.jpg') {
      throw Exception('Foto profil bukan milik akun ini.');
    }
    return firebaseClient.storage
        .from(_bucketName)
        .createSignedUrl(path, 60 * 60 * 24);
  }

  static Future<void> remove(String? path) async {
    final user = _requireUser();
    if (path != null && path.isNotEmpty && path != '${user.id}/avatar.jpg') {
      throw Exception('Foto profil bukan milik akun ini.');
    }
    if (path != null && path.isNotEmpty) {
      await firebaseClient.storage.from(_bucketName).remove([path]);
    }
    final updatedProfiles = await firebaseClient
        .from('profiles')
        .update({'avatar_path': null})
        .eq('id', user.id)
        .select('id');
    if (updatedProfiles.isEmpty) {
      throw Exception('Profil Firebase tidak ditemukan.');
    }
  }

  static User _requireUser() {
    final user = firebaseClient.auth.currentUser;
    if (user == null) throw StateError('Masuk ke akun terlebih dahulu.');
    return user;
  }
}
