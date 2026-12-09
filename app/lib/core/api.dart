import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'json.dart';

class ApiException implements Exception {
  final String message;
  final int status;
  ApiException(this.message, [this.status = 0]);
  @override
  String toString() => message;
}

/// Thin REST client for the EasyEV backend.
class Api {
  String base;
  String? token;
  void Function()? onUnauthorized;
  final http.Client _client = http.Client();

  Api(this.base);

  Uri _uri(String path, [Map<String, dynamic>? q]) {
    final clean = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
    final u = Uri.parse('$clean/api$path');
    if (q == null || q.isEmpty) return u;
    final qp = <String, String>{};
    q.forEach((k, v) {
      if (v != null && '$v'.isNotEmpty) qp[k] = '$v';
    });
    return u.replace(queryParameters: qp);
  }

  Future<J> get(String path, [Map<String, dynamic>? q]) => _send('GET', path, q: q);
  Future<J> post(String path, [Object? body]) => _send('POST', path, body: body ?? const {});
  Future<J> put(String path, [Object? body]) => _send('PUT', path, body: body ?? const {});
  Future<J> delete(String path) => _send('DELETE', path);

  Future<J> _send(String method, String path, {Map<String, dynamic>? q, Object? body}) async {
    final req = http.Request(method, _uri(path, q));
    req.headers['Content-Type'] = 'application/json';
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) req.body = jsonEncode(body);
    http.Response res;
    try {
      final streamed = await _client.send(req).timeout(const Duration(seconds: 75)); // free Render plan can take ~50 s to wake up
      res = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw ApiException('The EasyEV server is not responding. Check your internet connection and try again.');
    } catch (_) {
      throw ApiException('Cannot reach the EasyEV server. Check your internet connection and try again.');
    }
    J data;
    try {
      data = asJ(jsonDecode(utf8.decode(res.bodyBytes)));
    } catch (_) {
      data = {};
    }
    if (res.statusCode == 401 && token != null && !path.startsWith('/auth')) {
      onUnauthorized?.call();
    }
    if (res.statusCode >= 400) {
      throw ApiException(data['error']?.toString() ?? 'Something went wrong (${res.statusCode})', res.statusCode);
    }
    return data;
  }

  Future<bool> ping() async {
    try {
      final r = await http.get(_uri('/health')).timeout(const Duration(seconds: 60));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
