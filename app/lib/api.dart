import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// The Sanketak backend (same accounts and data as the website).
const String kBaseUrl = 'https://sanketak.floot.app';
String get kServerHost => Uri.parse(kBaseUrl).host;

class ApiException implements Exception {
  ApiException(this.message, [this.status = 0]);
  final String message;
  final int status;
  bool get isUnauthenticated => status == 401;
  @override
  String toString() => message;
}

/// Talks to the backend. It uses a session cookie and superjson bodies
/// ({"json": ...}), so the client keeps the cookie and wraps/unwraps payloads.
class Api {
  Api._();
  static final Api instance = Api._();

  static const _cookieKey = 'session_cookie';
  final http.Client _client = http.Client();
  String? _cookie;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _cookie = prefs.getString(_cookieKey);
  }

  bool get hasSession => _cookie != null && _cookie!.isNotEmpty;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_cookie != null) 'Cookie': _cookie!,
      };

  Future<void> _saveCookies(http.Response res) async {
    final raw = res.headers['set-cookie'];
    if (raw == null || raw.isEmpty) return;
    // Several cookies can arrive comma-joined; split only where a new name= starts.
    final parts = raw.split(RegExp(r',(?=\s*[A-Za-z0-9_\-\.]+=)'));
    final jar = <String, String>{};
    if (_cookie != null) {
      for (final c in _cookie!.split(';')) {
        final i = c.indexOf('=');
        if (i > 0) jar[c.substring(0, i).trim()] = c.substring(i + 1).trim();
      }
    }
    for (final p in parts) {
      final pair = p.split(';').first.trim();
      final i = pair.indexOf('=');
      if (i <= 0) continue;
      final name = pair.substring(0, i).trim();
      final value = pair.substring(i + 1).trim();
      final expired = p.toLowerCase().contains('max-age=0') || value.isEmpty;
      if (expired) {
        jar.remove(name);
      } else {
        jar[name] = value;
      }
    }
    _cookie = jar.entries.map((e) => '${e.key}=${e.value}').join('; ');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cookieKey, _cookie!);
  }

  Future<void> clearSession() async {
    _cookie = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cookieKey);
  }

  dynamic _unwrap(http.Response res) {
    dynamic body;
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      body = decoded is Map && decoded.containsKey('json') ? decoded['json'] : decoded;
    } catch (_) {
      body = null;
    }
    if (res.statusCode >= 400) {
      var msg = body is Map && body['error'] != null ? body['error'].toString() : 'Request failed (${res.statusCode})';
      // Validation errors come back as a JSON list; show something readable instead.
      if (msg.trimLeft().startsWith('[')) msg = 'Please check the details and try again';
      throw ApiException(msg, res.statusCode);
    }
    return body;
  }

  Future<dynamic> get(String path, [Map<String, String>? query]) async {
    final uri = Uri.parse('$kBaseUrl/_api/$path').replace(queryParameters: query);
    final res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 20));
    await _saveCookies(res);
    return _unwrap(res);
  }

  Future<dynamic> post(String path, Map<String, dynamic> body) async {
    final uri = Uri.parse('$kBaseUrl/_api/$path');
    final res = await _client
        .post(uri, headers: _headers, body: jsonEncode({'json': body}))
        .timeout(const Duration(seconds: 25));
    await _saveCookies(res);
    return _unwrap(res);
  }

  // ---------------- Auth ----------------
  Future<AppUser?> session() async {
    if (!hasSession) return null;
    try {
      final data = await get('auth/session');
      return AppUser.fromJson(data['user']);
    } on ApiException catch (e) {
      if (e.isUnauthenticated) {
        await clearSession();
        return null;
      }
      rethrow;
    }
  }

  Future<AppUser> login(String email, String password) async {
    final data = await post('auth/login_with_password', {'email': email, 'password': password});
    return AppUser.fromJson(data['user']);
  }

  Future<AppUser> register(String email, String password, String displayName) async {
    final data = await post('auth/register_with_password',
        {'email': email, 'password': password, 'displayName': displayName});
    return AppUser.fromJson(data['user']);
  }

  Future<void> logout() async {
    try {
      await post('auth/logout', {});
    } catch (_) {}
    await clearSession();
  }

  // ---------------- Vehicle ----------------
  Future<List<Device>> myDevices() async {
    final data = await get('devices/mine');
    return (data['devices'] as List).map((d) => Device.fromJson(d)).toList();
  }

  Future<Device> createDevice(String name, String riderName, String riderPhone) async {
    final data = await post('devices/create', {
      'name': name,
      if (riderName.isNotEmpty) 'riderName': riderName,
      if (riderPhone.isNotEmpty) 'riderPhone': riderPhone,
    });
    return Device.fromJson(data['device']);
  }

  Future<void> updateDevice(int deviceId, Map<String, dynamic> changes) =>
      post('devices/update', {'deviceId': deviceId, ...changes});

  Future<void> buzz(int deviceId) => post('devices/buzz', {'deviceId': deviceId});

  Future<void> startDemo(int deviceId) => post('demo/start', {'deviceId': deviceId});

  Future<Dashboard> dashboard(int deviceId) async {
    final data = await get('dashboard', {'deviceId': '$deviceId'});
    return Dashboard.fromJson(data);
  }

  // ---------------- Alerts & trips ----------------
  Future<List<AlertItem>> alerts(int deviceId) async {
    final data = await get('alerts/list', {'deviceId': '$deviceId'});
    return (data['alerts'] as List).map((a) => AlertItem.fromJson(a)).toList();
  }

  /// action: "cancel" (I'm OK, only during the 15 s window) or "acknowledge" (handled).
  Future<void> resolveAlert(int alertId, String action) =>
      post('alerts/resolve', {'alertId': alertId, 'action': action});

  Future<TripsData> trips(int deviceId) async {
    final data = await get('trips/list', {'deviceId': '$deviceId'});
    return TripsData.fromJson(data);
  }

  Future<TripDetail> tripDetail(int tripId) async {
    final data = await get('trips/detail', {'tripId': '$tripId'});
    return TripDetail.fromJson(data);
  }

  // ---------------- Emergency contacts ----------------
  Future<ContactsData> contacts(int deviceId) async {
    final data = await get('contacts/list', {'deviceId': '$deviceId'});
    return ContactsData.fromJson(data);
  }

  /// A t.me link that connects Telegram to a contact ("contact") or to the guardian ("guardian").
  Future<String> telegramLink({int? contactId, int? deviceId}) async {
    final data = await post(
      'telegram/link',
      contactId != null ? {'kind': 'contact', 'contactId': contactId} : {'kind': 'guardian', 'deviceId': deviceId},
    );
    return data['url'] as String;
  }

  /// Sends a test WhatsApp to one contact (checks automatic delivery works).
  Future<void> testContact(int contactId) => post('contacts/test', {'contactId': contactId});

  Future<void> addContact(int deviceId, String name, String phone, String relation) =>
      post('contacts/save', {
        'deviceId': deviceId,
        'name': name,
        'phone': phone,
        if (relation.isNotEmpty) 'relation': relation,
      });

  Future<void> deleteContact(int contactId) => post('contacts/delete', {'contactId': contactId});

  /// Links a contact's CallMeBot key (a test message is sent first), or unlinks with null.
  Future<void> linkWhatsapp(int contactId, String? apikey) =>
      post('contacts/whatsapp', {'contactId': contactId, 'apikey': apikey});
}
