/// Build-time and runtime configuration for EasyEV.
///
/// Override at build time, e.g.
///   flutter build apk --dart-define=API_BASE=http://192.168.1.36:4000 --dart-define=MAPBOX_TOKEN=pk.xxx
/// The server can also be switched inside the app: Profile → Settings → Server.
class AppConfig {
  /// Local laptop backend (same Wi-Fi as the phone).
  static const String localApi = String.fromEnvironment('API_BASE', defaultValue: 'http://192.168.1.36:4000');

  /// Placeholder for the Render deployment (Phase 1 → free hosting switch).
  static const String renderApi = String.fromEnvironment('RENDER_API', defaultValue: 'https://easyev-api.onrender.com');

  /// Android emulator → host machine.
  static const String emulatorApi = 'http://10.0.2.2:4000';

  /// Mapbox public token. When empty, the app uses OpenStreetMap tiles.
  static const String mapboxToken = String.fromEnvironment('MAPBOX_TOKEN', defaultValue: '');

  /// Demo location: Guindy, Chennai (used when GPS is off or the phone is outside Chennai).
  static const double demoLat = 13.0067;
  static const double demoLng = 80.2206;

  static const String appName = 'EasyEV';
  static const String version = '1.0.0 (Phase 1)';
}
