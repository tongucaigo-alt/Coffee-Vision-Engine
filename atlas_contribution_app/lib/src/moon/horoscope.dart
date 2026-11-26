import 'dart:convert';
import 'dart:io';
import 'package:uuid/uuid.dart';
import '../ai/ai_contract.dart';
import '../ai/ai_runtime.dart';
import '../ai/ai_transport.dart';
import '../user_profile_store.dart';
import 'dream_store.dart' show dreamDay;

// One explicitly defined publication day for all users, regardless of device zone.
String horoscopeDay(DateTime now) =>
    dreamDay(now.toUtc().add(const Duration(hours: 3)));

enum HoroscopeUnavailable implements Exception {
  unpublished('Bugünün yorumu henüz hazır değil.'),
  notConfigured('Günlük burç hizmeti henüz bağlanmadı.'),
  accessDenied(
    'Günlük burç hizmetine erişilemedi. Atlas bağlantını kontrol et.',
  );

  const HoroscopeUnavailable(this.message);

  final String message;
}

class DailyHoroscope {
  const DailyHoroscope({
    required this.day,
    required this.sign,
    required this.text,
    this.offline = false,
  });
  final String day, text;
  final ZodiacSign sign;
  final bool offline;
}

class HoroscopeService {
  HoroscopeService(
    this.directory, {
    required this.fetch,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;
  final Directory directory;
  final Future<Map<String, dynamic>> Function(ZodiacSign) fetch;
  final DateTime Function() now;
  static HoroscopeService forRuntime(Directory directory, AiRuntime? ai) {
    const unpublished = 'today_horoscope_unavailable';
    const notConfigured = 'horoscopes_not_configured';
    final transport = AiTransport(
      serviceUnavailableReasons: const {unpublished, notConfigured},
    );
    return HoroscopeService(
      directory,
      fetch: (sign) async {
        if (ai == null) throw HoroscopeUnavailable.notConfigured;
        final profile = (await ai.store.profiles())
            .where((p) => p.provider == AiProvider.atlas)
            .firstOrNull;
        if (profile == null) throw HoroscopeUnavailable.notConfigured;
        try {
          return await transport.request(
            profile,
            'GET',
            '/api/ai/v1/horoscopes/${sign.name}',
            await ai.key(profile),
          );
        } on AiFailure catch (error) {
          switch (error.reason) {
            case unpublished:
              throw HoroscopeUnavailable.unpublished;
            case notConfigured:
              throw HoroscopeUnavailable.notConfigured;
          }
          if (error.code == 'http_401' || error.code == 'http_403') {
            throw HoroscopeUnavailable.accessDenied;
          }
          rethrow;
        }
      },
    );
  }

  File _file(ZodiacSign sign) => File('${directory.path}/${sign.name}.json');
  DailyHoroscope _decode(
    Map<String, dynamic> data,
    ZodiacSign sign, {
    bool offline = false,
  }) {
    if (data['version'] != 1 ||
        data['day'] != horoscopeDay(now()) ||
        data['sign'] != sign.name ||
        data['timeZone'] != 'Europe/Istanbul' ||
        data['text'] is! String ||
        (data['text'] as String).trim().isEmpty ||
        (data['text'] as String).length > 12000) {
      throw const FormatException('Bugünün burç yorumu henüz hazır değil.');
    }
    return DailyHoroscope(
      day: data['day'] as String,
      sign: sign,
      text: data['text'] as String,
      offline: offline,
    );
  }

  Future<DailyHoroscope?> cached(ZodiacSign sign) async {
    try {
      return _decode(
        Map<String, dynamic>.from(
          jsonDecode(await _file(sign).readAsString()) as Map,
        ),
        sign,
        offline: true,
      );
    } catch (_) {
      return null;
    }
  }

  Future<DailyHoroscope> today(ZodiacSign sign) async {
    final local = await cached(sign);
    // A cached reading is immutable within its publication day: no fetch/AI per opening.
    if (local != null) return local;
    final data = await fetch(sign);
    final reading = _decode(data, sign);
    await directory.create(recursive: true);
    final pending = File(
      '${directory.path}/${sign.name}.${const Uuid().v4()}.pending',
    );
    await pending.writeAsString(jsonEncode(data), flush: true);
    await pending.rename(_file(sign).path);
    return reading;
  }
}
