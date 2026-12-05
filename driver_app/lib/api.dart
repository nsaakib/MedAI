import 'dart:convert';

import 'package:http/http.dart' as http;

/// The Med.ai server. Set at build time:
/// flutter build apk --dart-define=API_BASE_URL=https://your-server
const apiBase = String.fromEnvironment('API_BASE_URL');

/// HTTPS, or plain HTTP only to this phone itself (USB sandbox through adb reverse).
bool allowedBase(String base) {
  final uri = Uri.tryParse(base);
  if (uri == null || uri.host.isEmpty) return false;
  if (uri.scheme == 'https') return true;
  return uri.scheme == 'http' && (uri.host == '127.0.0.1' || uri.host == 'localhost');
}

/// Drivers sign in with their mobile number; the server stores it as a login address.
String? driverLogin(String input) {
  var phone = input.replaceAll(RegExp(r'[\s()-]'), '');
  if (phone.startsWith('+88')) {
    phone = phone.substring(3);
  } else if (phone.startsWith('88')) {
    phone = phone.substring(2);
  }
  return RegExp(r'^01[0-9]{9}$').hasMatch(phone) ? '$phone@driver.medai.local' : null;
}

class ApiError implements Exception {
  ApiError(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}

class Api {
  Api(this.base, {http.Client? client}) : _client = client ?? http.Client();
  final String base;
  final http.Client _client;
  String? token;

  Future<dynamic> call(String method, String path, [Object? body]) async {
    final request = http.Request(method, Uri.parse('$base/api$path'))
      ..headers['Content-Type'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);
    final http.Response response;
    try {
      response = await http.Response.fromStream(
          await _client.send(request).timeout(const Duration(seconds: 8)));
    } catch (_) {
      throw ApiError(0, 'offline');
    }
    if (response.statusCode == 204 || response.bodyBytes.isEmpty) {
      if (response.statusCode >= 400) throw ApiError(response.statusCode, 'HTTP ${response.statusCode}');
      return null;
    }
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (response.statusCode >= 400) {
      final detail = data is Map ? data['detail'] : null;
      throw ApiError(response.statusCode,
          detail is String ? detail : 'Request not confirmed (${response.statusCode}).');
    }
    return data;
  }
}
