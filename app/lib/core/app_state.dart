import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'config.dart';
import 'json.dart';

class AppState extends ChangeNotifier {
  final SharedPreferences prefs;
  late final Api api;

  J? user;
  List<J> vehicles = [];
  J? activeVehicle;
  int unread = 0;
  String? activeSessionId;
  String? familyName;

  ThemeMode themeMode;
  String mapProvider; // 'osm' | 'mapbox'
  bool forceDemoLocation;
  LatLng location = const LatLng(AppConfig.demoLat, AppConfig.demoLng);
  bool locationIsReal = false;
  bool introSeen;

  VoidCallback? onLoggedOut;

  AppState(this.prefs)
      : themeMode = ThemeMode.values[(prefs.getInt('theme') ?? 0).clamp(0, 2)],
        mapProvider = prefs.getString('map') ?? 'osm',
        forceDemoLocation = prefs.getBool('demoLoc') ?? false,
        introSeen = prefs.getBool('introSeen') ?? false {
    api = Api(prefs.getString('apiBase') ?? AppConfig.renderApi)..token = prefs.getString('token');
    api.onUnauthorized = () => logout();
  }

  bool get hasToken => api.token != null;
  bool get signedIn => api.token != null && user != null;
  String get firstName => (user?.s('name') ?? '').split(' ').first;
  Map<String, dynamic> get loc => {'lat': location.latitude, 'lng': location.longitude};

  Future<void> setToken(String t) async {
    api.token = t;
    await prefs.setString('token', t);
  }

  Future<void> loadMe() async {
    final r = await api.get('/me');
    final fresh = r['token'] as String?;
    if (fresh != null && api.token != null) await setToken(fresh);
    user = r.m('user');
    vehicles = r.l('vehicles');
    activeVehicle = r.mo('activeVehicle');
    unread = r.i('unread');
    activeSessionId = r['activeSessionId'] as String?;
    familyName = r['family'] as String?;
    notifyListeners();
  }

  Future<void> refreshQuiet() async {
    try {
      await loadMe();
    } catch (_) {}
  }

  Future<void> logout() async {
    api.token = null;
    user = null;
    vehicles = [];
    activeVehicle = null;
    await prefs.remove('token');
    notifyListeners();
    onLoggedOut?.call();
  }

  Future<void> setIntroSeen() async {
    introSeen = true;
    await prefs.setBool('introSeen', true);
  }

  void setTheme(ThemeMode m) {
    themeMode = m;
    prefs.setInt('theme', m.index);
    notifyListeners();
  }

  void setMapProvider(String p) {
    mapProvider = p;
    prefs.setString('map', p);
    notifyListeners();
  }

  Future<void> setApiBase(String base) async {
    api.base = base.trim();
    await prefs.setString('apiBase', api.base);
    notifyListeners();
  }

  Future<void> setForceDemoLocation(bool v) async {
    forceDemoLocation = v;
    await prefs.setBool('demoLoc', v);
    await refreshLocation();
  }

  /// Uses real GPS when available and inside the Chennai test region; otherwise the demo location.
  Future<void> refreshLocation() async {
    if (forceDemoLocation) {
      _setLoc(const LatLng(AppConfig.demoLat, AppConfig.demoLng), false);
      return;
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception('off');
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) throw Exception('denied');
      final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)));
      final here = LatLng(p.latitude, p.longitude);
      final dist = const Distance().as(LengthUnit.Kilometer, here, const LatLng(13.0827, 80.2707));
      _setLoc(dist < 80 ? here : const LatLng(AppConfig.demoLat, AppConfig.demoLng), dist < 80);
    } catch (_) {
      _setLoc(const LatLng(AppConfig.demoLat, AppConfig.demoLng), false);
    }
  }

  void _setLoc(LatLng l, bool real) {
    location = l;
    locationIsReal = real;
    notifyListeners();
    if (hasToken) {
      api.put('/me', {'location': {'lat': l.latitude, 'lng': l.longitude}}).catchError((_) => <String, dynamic>{});
    }
  }
}
