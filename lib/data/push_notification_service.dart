import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';

import 'firebase_client.dart';

class PushNotificationService {
  PushNotificationService._();

  static String? _token;

  static Future<void> initialize() async {
    if (!isFirebaseConfigured) return;
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);
    FirebaseMessaging.instance.onRegistered.listen((token) {
      _token = token;
      unawaited(_registerToken(token));
    });
    await messaging.register();
  }

  static Future<void> syncToken() async {
    if (firebaseClient.auth.currentUser == null) return;
    await FirebaseMessaging.instance.register();
  }

  static Future<void> removeToken() async {
    final token = _token;
    if (token == null || firebaseClient.auth.currentUser == null) return;
    await firebaseClient.from('push_tokens').delete().eq('token', token);
    await FirebaseMessaging.instance.unregister();
    _token = null;
  }

  static Future<void> _registerToken(String token) async {
    if (firebaseClient.auth.currentUser == null) return;
    await firebaseClient.rpc(
      'register_push_token',
      params: {'p_token': token, 'p_platform': 'android'},
    );
  }
}
