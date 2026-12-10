import 'package:supabase_flutter/supabase_flutter.dart';

const supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://rqvsmcxykcmwzepaumzu.supabase.co',
);
const supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
);
const supabaseAuthCallbackUrl = 'id.tokokita.app://auth-callback';

bool get isSupabaseConfigured => supabasePublishableKey.isNotEmpty;

Future<void> initializeSupabase() async {
  if (!isSupabaseConfigured) {
    throw StateError(
      'SUPABASE_PUBLISHABLE_KEY must be supplied using --dart-define.',
    );
  }
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );
}

SupabaseClient get supabaseClient => Supabase.instance.client;
