import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'api.dart';

class DoctorListing {
  DoctorListing(Map<String, dynamic> fields)
    : _fields = Map.unmodifiable(fields);
  final Map<String, dynamic> _fields;
  String field(String key) => (_fields[key]?.toString() ?? '').trim();
  String get id => '${field('doctor_id')}:${field('hospital_id')}';
  String get name => field('full_name');

  /// 'male', 'female', or '' when the source does not say.
  String get gender {
    final g = field('gender').toLowerCase();
    if (['male', 'm', 'পুরুষ'].contains(g)) return 'male';
    if (['female', 'f', 'মহিলা', 'নারী'].contains(g)) return 'female';
    return '';
  }

  /// Two letters for the avatar, skipping titles such as Dr., Prof., Md.
  String get initials {
    const titles = {
      'dr',
      'prof',
      'professor',
      'assoc',
      'asst',
      'brig',
      'gen',
      'col',
      'lt',
      'maj',
      'md',
      'mohammad',
      'mohammed',
      'muhammad',
      'mohd',
      'mst',
      'mrs',
      'mr',
      'ms',
      'sheikh',
      'sk',
    };
    final words = name
        .split(RegExp(r'[\s.]+'))
        .where((w) => w.isNotEmpty && !titles.contains(w.toLowerCase()))
        .toList();
    if (words.isEmpty) return name.isEmpty ? '?' : name[0].toUpperCase();
    final first = words.first.characters.first.toUpperCase();
    return words.length == 1
        ? first
        : first + words.last.characters.first.toUpperCase();
  }

  String get hospital => field('hospital_name');
  String get division => field('division');
  String get district => field('district');
  String get hours => field('visiting_hours');
  String get location => [
    district,
    if (district != division) division,
  ].where((part) => part.isNotEmpty).join(', ');
  List<String> get specialties => field('specialties')
      .split('|')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  String get specialty => specialties.join(' · ');
  Uri? url(String key) {
    final uri = Uri.tryParse(field(key));
    return uri?.scheme == 'https' && uri!.host.isNotEmpty ? uri : null;
  }

  Uri? get phone {
    final digits = field(
      'appointment_hotline',
    ).replaceAll(RegExp(r'[ ()-]'), '');
    return RegExp(r'^\+?\d{4,15}$').hasMatch(digits)
        ? Uri(scheme: 'tel', path: digits)
        : null;
  }

  bool matchesSpecialty(String selected) {
    const aliases = <String, Set<String>>{
      "internal medicine": {"internal medicine", "medicine"},
      "cardiology": {"cardiology", "interventional cardiology"},
      "neurology": {"neuro medicine", "neurology"},
      "orthopedics": {
        "orthopaedic surgery",
        "orthopaedics",
        "orthopedic surgery",
        "orthopedics",
      },
      "pulmonology": {"chest diseases", "pulmonology", "respiratory medicine"},
      "gastroenterology": {
        "gastroenterology",
        "gastrointestinal & liver diseases",
      },
      "dermatology": {"dermatology & venereology"},
      "ent": {"ent"},
      "pediatrics": {"newborn & child medicine", "pediatrics"},
      "endocrinology": {"endocrinology"},
      "nephrology": {"kidney diseases", "nephrology"},
      "urology": {"urology"},
      "gynecology": {"gynaecology & obstetrics", "obstetrics & gynecology"},
    };
    final normalized = selected.trim().toLowerCase();
    final options = aliases[normalized] ?? {normalized};
    return specialties.any(
      (name) => options.contains(name.trim().toLowerCase()),
    );
  }

  bool matches(String query, String? area, String? selectedSpecialty) =>
      (area == null || division == area) &&
      (selectedSpecialty == null || matchesSpecialty(selectedSpecialty)) &&
      query
          .trim()
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .every(
            (word) => [
              name,
              hospital,
              district,
              division,
              specialty,
            ].join(' ').toLowerCase().contains(word),
          );
}

class DoctorsDirectory {
  static const _project = String.fromEnvironment('SUPABASE_URL');
  static const _key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static bool get _supabase => _project.isNotEmpty && _key.isNotEmpty;

  /// The Med.ai server always serves the directory (GET /api/doctors), so a
  /// list updated on the server reaches phones without a new APK.
  static bool get hasRemote => true;

  static List<DoctorListing> decode(String raw) {
    final rows = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    return rows
        .where((row) => row['hospital_id'] != null)
        .map(DoctorListing.new)
        .toList()
      ..sort((a, b) {
        final result = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        return result != 0 ? result : a.id.compareTo(b.id);
      });
  }

  static Future<File> _cacheFile() async => File(
    '${(await getApplicationSupportDirectory()).path}/doctors_directory.json',
  );

  /// Best list available offline: the last one downloaded from the server,
  /// else the copy shipped inside the app.
  static Future<List<DoctorListing>> bundled() async {
    try {
      final rows = decode(await (await _cacheFile()).readAsString());
      if (rows.isNotEmpty) return rows;
    } catch (_) {
      // No download yet, or no file storage (tests): use the shipped copy.
    }
    return decode(await rootBundle.loadString('assets/doctors_directory.json'));
  }

  /// Fresh list from the server; saved on the phone for offline use.
  static Future<List<DoctorListing>> remote() async {
    final rows = _supabase ? await _fromSupabase() : await _fromServer();
    if (rows.isNotEmpty) {
      try {
        await (await _cacheFile()).writeAsString(
          jsonEncode([for (final r in rows) r._fields]),
        );
      } catch (_) {}
    }
    return rows;
  }

  static Future<List<DoctorListing>> _fromServer() async {
    final response = await http
        .get(Uri.parse('${Api.baseUrl}/api/doctors'))
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw StateError(
        'Doctor directory returned HTTP ${response.statusCode}.',
      );
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    return decode(jsonEncode((body as Map)['doctors']));
  }

  static Future<List<DoctorListing>> _fromSupabase() async {
    final project = Uri.parse(_project);
    if (project.scheme != 'https' ||
        !project.host.endsWith('.supabase.co') ||
        !_key.startsWith('sb_publishable_')) {
      throw const FormatException(
        'Use a Supabase project URL and publishable key.',
      );
    }
    const fields =
        'doctor_id,full_name,qualifications,designation,special_interests,'
        'bmdc_registration,profile_image_url,source_url,last_verified,is_verified,'
        'hospital_id,hospital_name,hospital_address,district,division,'
        'appointment_hotline,visiting_hours,consultation_fee_bdt,appointment_url,specialties';
    final client = http.Client();
    try {
      const pageSize = 100;
      final result = <DoctorListing>[];
      for (var page = 0; page < 50; page++) {
        final uri = project.replace(
          path: '/rest/v1/doctor_directory',
          queryParameters: {
            'select': fields,
            'hospital_id': 'not.is.null',
            'order': 'full_name.asc,doctor_id.asc,hospital_id.asc',
            'limit': '$pageSize',
            'offset': '${page * pageSize}',
          },
        );
        final response = await client
            .get(uri, headers: {'apikey': _key})
            .timeout(const Duration(seconds: 8));
        if (response.statusCode != 200 && response.statusCode != 206) {
          throw StateError(
            'Doctor directory returned HTTP ${response.statusCode}.',
          );
        }
        final records = decode(utf8.decode(response.bodyBytes));
        result.addAll(records);
        if (records.length < pageSize) return result;
      }
      throw StateError('Directory is larger than the supported page count.');
    } finally {
      client.close();
    }
  }
}

/// Patient star ratings. The server publishes an average only after
/// [DoctorRatings.minimum] accounts have rated, so [average] can be null
/// even when [count] is above zero.
class DoctorRating {
  const DoctorRating(this.count, this.average);
  final int count;
  final double? average;

  static DoctorRating from(Object? json) {
    final m = json is Map ? json : const {};
    return DoctorRating(
      (m['count'] as num?)?.toInt() ?? 0,
      (m['average'] as num?)?.toDouble(),
    );
  }
}

class DoctorRatings {
  static int minimum = 3;

  static Future<Map<String, DoctorRating>> all(Api api) async {
    final data = await api.request('GET', '/doctors/ratings');
    minimum = (data['minimum'] as num?)?.toInt() ?? minimum;
    final raw = data['ratings'];
    return {
      if (raw is Map)
        for (final e in raw.entries) '${e.key}': DoctorRating.from(e.value),
    };
  }

  static Future<int> mine(Api api, String doctorId) async {
    final data = await api.request('GET', '/doctors/ratings/mine');
    final raw = data['ratings'];
    return raw is Map ? (raw[doctorId] as num?)?.toInt() ?? 0 : 0;
  }

  /// [stars] 1-5 sets the account's rating; 0 removes it.
  static Future<DoctorRating> rate(Api api, String doctorId, int stars) async {
    final data = await api.request('POST', '/doctors/rating', {
      'doctor': doctorId,
      'stars': stars,
    });
    return DoctorRating.from(data);
  }
}
