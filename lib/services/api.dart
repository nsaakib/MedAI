import 'dart:convert';

import 'package:http/http.dart' as http;
import 'purchase_math.dart';

// Some prescriptions put the strength only in the medicine name.
String lookupStrength(String name, String strength) {
  final suffix = RegExp(
    r'^[a-z][a-z -]*\s+(\d+(?:\.\d+)?)\s*(mg|mcg|g|iu)$',
    caseSensitive: false,
  ).firstMatch(name.trim());
  if (suffix == null ||
      (strength.trim().isNotEmpty && strength.trim() != suffix[1])) {
    return strength;
  }
  return '${suffix[1]}${suffix[2]!.toLowerCase()}';
}

class ApiError implements Exception {
  ApiError(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}

class Api {
  static const baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );
  String? token;
  void Function()? onUnauthorized;
  final http.Client client;
  Api({http.Client? client}) : client = client ?? http.Client();

  Future<Map<String, dynamic>> resolvePrice(
    String name,
    String strength,
    String form,
  ) async {
    final normalized = asciiUnits(name).trim().toLowerCase()
        .replaceAll(RegExp(r'[\u200b-\u200d\ufeff]'), '');
    final zopride = RegExp(
      r'^(?:(?:tab|tablet)\.?\s*)?zopride(?:[\s–-]*50\s*(?:mg)?)?(?:\s+(?:tablet|tab)\.?)?$',
    ).hasMatch(normalized);
    final dose = strengthKey(strength);
    if (zopride &&
        const {'', '50', '50mg'}.contains(dose) &&
        (form.trim().isEmpty || quantityFormKey(form) == 'tablet')) {
      // Fetch the live listing even when the server's search index misses it.
      const url = 'https://www.arogga.com/product/86910/zopride-50-tablet-50mg';
      final q = await request('POST', '/market/quote', {'product_url': url});
      if ('${q['product_id']}' == '86910' &&
          '${q['product_name']}'.trim().toLowerCase() == 'zopride 50' &&
          strengthKey('${q['strength']}') == '50mg' &&
          quantityFormKey('${q['form']}') == 'tablet') {
        return Map<String, dynamic>.from(q);
      }
      throw ApiError(409, 'Check the product name, strength and form on Arogga.');
    }
    final q = await request('POST', '/market/resolve', {
      'name': name,
      'strength': lookupStrength(name, strength),
      'form': form,
    });
    return Map<String, dynamic>.from(q);
  }

  Future<dynamic> request(String method, String path, [Object? body]) async {
    final requestToken = token;
    final req = http.Request(method, Uri.parse('$baseUrl/api$path'));
    req.headers['Content-Type'] = 'application/json';
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) req.body = jsonEncode(body);
    final http.Response response;
    final timeout =
        (path.startsWith('/documents/') &&
                (path.endsWith('/extract') || path.endsWith('/classify'))) ||
            path.startsWith('/assistant/threads/') ||
            path == '/report-chat'
        ? const Duration(minutes: 6)
        // A first supplier search renders the page in a browser (~1 min).
        : path == '/market/resolve'
        ? const Duration(minutes: 3)
        : const Duration(seconds: 60);
    try {
      response = await http.Response.fromStream(
        await client.send(req).timeout(timeout),
      ).timeout(timeout);
    } catch (_) {
      throw ApiError(
        0,
        'Could not reach Med.ai. Check your internet connection and try again.',
      );
    }
    dynamic data;
    try {
      data = response.body.isEmpty ? null : jsonDecode(response.body);
    } catch (_) {
      throw ApiError(
        response.statusCode,
        'The server returned an unexpected response.',
      );
    }
    if (response.statusCode == 401 &&
        !path.startsWith('/auth/') &&
        requestToken == token) {
      onUnauthorized?.call();
    }
    if (response.statusCode >= 400) {
      final detail = data is Map ? data['detail'] : null;
      throw ApiError(
        response.statusCode,
        detail is String
            ? detail
            : detail is List && detail.isNotEmpty
            ? 'Check ${detail.first['loc']?.last ?? 'input'}: ${detail.first['msg'] ?? 'invalid value'}'
            : response.statusCode == 409
            ? 'Record changed on another device. Resolve the sync conflict.'
            : 'Request rejected (${response.statusCode}). Check your entered data.',
      );
    }
    return data;
  }

  Future<Map<String, dynamic>> upload(
    String id,
    List<int> bytes,
    String kind,
    String language,
  ) async {
    final req = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/documents'),
    );
    req.headers['Authorization'] = 'Bearer $token';
    req.fields.addAll({'client_id': id, 'kind': kind, 'language': language});
    req.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: 'document.jpg'),
    );
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await client.send(req).timeout(const Duration(seconds: 70)),
      ).timeout(const Duration(seconds: 70));
    } catch (_) {
      throw ApiError(
        0,
        'The image could not be uploaded. Check Tailscale and your connection, then retry. Your queued photo is kept.',
      );
    }
    if (response.statusCode >= 400) {
      final reason = switch (response.statusCode) {
        401 => 'Sign in again before uploading this prescription.',
        413 => 'This image is too large. Choose a smaller prescription photo.',
        415 => 'The image format is unsupported. Select a JPG or PNG photo.',
        409 =>
          'This upload conflicts with an existing document. Select the prescription photo again.',
        _ =>
          'Document upload failed (${response.statusCode}). Your queued photo is kept; retry when connected.',
      };
      throw ApiError(response.statusCode, reason);
    }
    return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
  }

  Future<List<int>> image(String id) async {
    final r = await client
        .get(
          Uri.parse('$baseUrl/api/documents/$id'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 60));
    if (r.statusCode != 200)
      throw ApiError(r.statusCode, 'Could not load document');
    return r.bodyBytes;
  }

  void close() => client.close();
}
