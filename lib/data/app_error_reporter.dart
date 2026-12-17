import 'dart:async';

import 'firebase_client.dart';

class AppErrorReporter {
  AppErrorReporter._();

  static Future<void> report(String source, Object error) async {
    if (!isFirebaseConfigured) return;
    final user = firebaseClient.auth.currentUser;
    if (user == null) return;
    try {
      await firebaseClient.rpc(
        'report_app_error',
        params: {
          'p_source': source,
          'p_error_code': error.runtimeType.toString(),
        },
      );
    } on Exception {
      // Error reporting must never interrupt the app's main flow.
    }
  }
}
