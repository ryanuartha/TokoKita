import 'dart:async';

import 'supabase_client.dart';

class AppErrorReporter {
  AppErrorReporter._();

  static Future<void> report(String source, Object error) async {
    if (!isSupabaseConfigured) return;
    final user = supabaseClient.auth.currentUser;
    if (user == null) return;
    try {
      await supabaseClient.rpc(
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
