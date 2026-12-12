import 'dart:convert';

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
  bool locAsked;

  /// Battery % at which the driver wants to be pointed to a charger (Trip planner and drive).
  int lowLimit;

  VoidCallback? onLoggedOut;

  AppState(this.prefs)
      : themeMode = ThemeMode.values[(prefs.getInt('theme') ?? 0).clamp(0, 2)],
        mapProvider = prefs.getString('map') ?? 'osm',
        forceDemoLocation = prefs.getBool('demoLoc') ?? false,
        introSeen = prefs.getBool('introSeen') ?? false,
        locAsked = prefs.getBool('locAsked') ?? false,
        lowLimit = prefs.getInt('lowLimit') ?? 30 {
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
    if (await _restoreFromBackup()) return loadMe();
    _backup();
    unread = r.i('unread');
    activeSessionId = r['activeSessionId'] as String?;
    familyName = r['family'] as String?;
    notifyListeners();
  }

  /// A copy of the profile and vehicles kept on the phone. If the cloud server was reset (free hosting wipes its data
  /// on restart) the account is re-created from this copy, so the driver never has to enter car details again.
  void _backup() {
    final u = user;
    if (u == null || u.s('name').isEmpty || vehicles.isEmpty) return;
    prefs.setString('backup_${u.s('id')}', jsonEncode({'name': u.s('name'), 'email': u.s('email'), 'emergencyContacts': u['emergencyContacts'] ?? [], 'vehicles': vehicles, 'activeId': activeVehicle?.s('id')}));
  }

  Future<bool> _restoreFromBackup() async {
    final u = user;
    if (u == null || u['restored'] != true) return false;
    final raw = prefs.getString('backup_${u.s('id')}');
    if (raw == null || prefs.getBool('restored_${u.s('id')}') == true) return false;
    if (u.s('name').isNotEmpty && vehicles.isNotEmpty) return false;
    try {
      final b = jsonDecode(raw) as Map<String, dynamic>;
      await prefs.setBool('restored_${u.s('id')}', true);
      final contacts = b['emergencyContacts'];
      final profile = <String, dynamic>{
        if ((b['name'] ?? '').toString().isNotEmpty) 'name': b['name'],
        if ((b['email'] ?? '').toString().isNotEmpty) 'email': b['email'],
        if (contacts is List && contacts.isNotEmpty) 'emergencyContacts': contacts,
      };
      if (u.s('name').isEmpty && profile.isNotEmpty) await api.put('/me', profile);
      if (vehicles.isEmpty) {
        String? newActive;
        for (final v in (b['vehicles'] as List? ?? [])) {
          final m = Map<String, dynamic>.from(v as Map);
          final r = await api.post('/vehicles', m);
          if (m['id'] == b['activeId']) newActive = (r['vehicle'] as Map?)?['id'] as String?;
        }
        if (newActive != null) await api.post('/vehicles/$newActive/activate', {});
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> setLowLimit(int v) async {
    lowLimit = v;
    await prefs.setInt('lowLimit', v);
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
  /// Shows the system permission dialog once. Returns as soon as the user answers; never waits for a GPS fix.
  Future<void> requestLocationPermission() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    } catch (_) {}
    locAsked = true;
    await prefs.setBool('locAsked', true);
  }

  Future<void> refreshLocation({bool ask = false}) async {
    if (forceDemoLocation) {
      _setLoc(const LatLng(AppConfig.demoLat, AppConfig.demoLng), false);
      return;
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception('off');
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied && ask) {
        perm = await Geolocator.requestPermission();
        locAsked = true;
        await prefs.setBool('locAsked', true);
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) throw Exception('denied');
      // A fix can take a long time indoors, so use the last known position first and give the live fix a hard 12 s limit.
      final Position? last = await Geolocator.getLastKnownPosition();
      Position? p = last;
      try {
        p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium)).timeout(const Duration(seconds: 12));
      } catch (_) {
        if (last == null) rethrow;
        p = last;
      }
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
