import 'dart:convert';
import 'package:flutter/services.dart';
import '../user_profile_store.dart';

enum StoryKind { relationship, friendship }

String zodiacPairKey(ZodiacSign first, ZodiacSign second) {
  final signs = [first.index, second.index]..sort();
  return '${ZodiacSign.values[signs[0]].name}:${ZodiacSign.values[signs[1]].name}';
}

/// Bundled editorial content. No daily horoscope service or network dependency.
class ZodiacStories {
  ZodiacStories._(this._pairs);
  final Map<String, dynamic> _pairs;
  static Future<ZodiacStories> load({AssetBundle? bundle}) async =>
      ZodiacStories.fromJson(
        jsonDecode(
              await (bundle ?? rootBundle).loadString(
                'assets/moon-zodiac-stories-v1.json',
              ),
            )
            as Map<String, dynamic>,
      );

  factory ZodiacStories.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1 || json['pairs'] is! Map) {
      throw const FormatException('Hikâyeler okunamadı.');
    }
    final pairs = Map<String, dynamic>.from(json['pairs'] as Map);
    final texts = <String>{};
    for (final first in ZodiacSign.values) {
      for (final second in ZodiacSign.values.skip(first.index)) {
        final pair = pairs[zodiacPairKey(first, second)];
        if (pair is! Map) throw const FormatException('Eksik eşleşme.');
        for (final kind in StoryKind.values) {
          final text = pair[kind.name];
          if (text is! String || text.trim().isEmpty || !texts.add(text)) {
            throw const FormatException('Eksik veya yinelenen hikâye.');
          }
        }
      }
    }
    if (pairs.length != 78 || texts.length != 156) {
      throw const FormatException('Hikâye kapsamı eksik.');
    }
    return ZodiacStories._(pairs);
  }
  String story(ZodiacSign first, ZodiacSign second, StoryKind kind) =>
      (_pairs[zodiacPairKey(first, second)] as Map)[kind.name] as String;
}
