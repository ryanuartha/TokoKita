# TokoKita Front-End

Flutter application for the TokoKita storefront and administration flows.
Feature and backend details are documented in the [repository README](../README.md)
and [Back-End/README.md](../Back-End/README.md).

## Local setup

Create a local configuration file:

```powershell
Copy-Item config/local.example.json config/local.json
```

Set `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` in `config/local.json`.
Use only a public Supabase key; never put a service-role key, Midtrans Server
Key, or Biteship API key in the Flutter app.

Run these commands from `Front-End/`:

```shell
flutter pub get
flutter analyze
flutter test
flutter run --dart-define-from-file=config/local.json
```

## Android build

```shell
flutter build appbundle --release --dart-define-from-file=config/local.json
```

The bundle is created under
`build/app/outputs/bundle/release/app-release.aab`. Configure a private upload
key before distributing a release build. Do not commit keystores or signing
properties.
