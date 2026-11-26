import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/moon/wish_store.dart';
import 'package:atlas_contribution_app/src/moon/intuition_round.dart';
import 'package:atlas_contribution_app/src/moon/zodiac_stories.dart';
import 'package:atlas_contribution_app/src/user_profile_store.dart';

class _Pick implements Random {
  _Pick(this.value);
  final int value;
  int calls = 0;
  @override
  int nextInt(int max) {
    expect(max, 3);
    calls++;
    return value;
  }

  @override
  bool nextBool() => throw UnimplementedError();
  @override
  double nextDouble() => throw UnimplementedError();
}

void main() {
  late Directory temp;
  setUp(
    () async => temp = await Directory.systemTemp.createTemp('atlas-wishes-'),
  );
  tearDown(() async => temp.delete(recursive: true));

  test(
    'unchecked release writes nothing, including reopening and duplicate taps',
    () async {
      final directory = Directory('${temp.path}/never-created');
      final release = WishRelease(WishStore(directory));
      expect(
        await release.release('Sentetik kayıtsız dilek', save: false),
        true,
      );
      expect(
        await release.release('Sentetik kayıtsız dilek', save: false),
        false,
      );
      expect(await directory.exists(), false);
      expect(await WishStore(directory).entries(), isEmpty);
      expect(await directory.exists(), false);
      expect(await temp.list(recursive: true).toList(), isEmpty);
    },
  );
  test(
    'opt-in release double tap saves exactly one, date survives reopen; delete persists',
    () async {
      final directory = Directory('${temp.path}/wishes');
      final release = WishRelease(WishStore(directory));
      final date = DateTime(2026, 11, 16, 23, 59);
      final results = await Future.wait([
        release.release('Sentetik kayıtlı dilek', save: true, date: date),
        release.release('Sentetik kayıtlı dilek', save: true, date: date),
      ]);
      expect(results, [true, false]);
      final rows = await WishStore(directory).entries();
      expect(rows, hasLength(1));
      expect(rows.single.date, date);
      expect(rows.single.text, 'Sentetik kayıtlı dilek');
      await WishStore(directory).delete(rows.single.id);
      expect(await WishStore(directory).entries(), isEmpty);
      expect(
        await File('${directory.path}/wishes.json').readAsString(),
        isNot(contains('Sentetik kayıtlı dilek')),
      );
    },
  );
  test(
    'same day multiple wishes sort newest first; concurrent store writes do not lose entries',
    () async {
      final dir = Directory('${temp.path}/wishes');
      await Future.wait([
        WishStore(
          dir,
        ).save('Birinci sentetik dilek', DateTime(2026, 11, 15, 10), id: 'a'),
        WishStore(
          dir,
        ).save('İkinci sentetik dilek', DateTime(2026, 11, 16, 11), id: 'b'),
        WishStore(
          dir,
        ).save('Üçüncü sentetik dilek', DateTime(2026, 11, 16, 12), id: 'c'),
      ]);
      expect((await WishStore(dir).entries()).map((e) => e.id), [
        'c',
        'b',
        'a',
      ]);
    },
  );
  test(
    'bad file is never overwritten; failed saved release can retry or release privately',
    () async {
      final dir = await Directory('${temp.path}/wishes').create();
      final file = File('${dir.path}/wishes.json');
      await file.writeAsString('{bad');
      final release = WishRelease(WishStore(dir));
      await expectLater(
        release.release('Sentetik hata dileği', save: true),
        throwsFormatException,
      );
      expect(release.released, false);
      expect(await file.readAsString(), '{bad');
      expect(await release.release('Sentetik hata dileği', save: false), true);
      expect(await file.readAsString(), '{bad');
    },
  );
  test('disk failure preserves release for retry, no false success', () async {
    final file = await File('${temp.path}/blocked').writeAsString('block');
    final release = WishRelease(WishStore(Directory('${file.path}/wishes')));
    await expectLater(
      release.release('Sentetik disk hatası', save: true),
      throwsA(isA<FileSystemException>()),
    );
    expect(release.released, false);
    expect(await release.release('Sentetik disk hatası', save: false), true);
  });
  test('empty wish never writes', () async {
    expect(await WishRelease(WishStore(temp)).release('  ', save: true), false);
    expect(await temp.list().toList(), isEmpty);
  });
  test(
    'each star is drawn once before a choice and first choice locks permanently',
    () {
      for (var star = 0; star < 3; star++) {
        final random = _Pick(star);
        final round = IntuitionRound(random: random);
        expect(random.calls, 1);
        expect(round.star, star);
        expect(round.selected, null);
        expect(round.select((star + 1) % 3), true);
        expect(round.select(star), false);
        expect(round.star, star);
        expect(round.selected, (star + 1) % 3);
        expect(random.calls, 1);
      }
    },
  );
  test(
    'fresh rounds clear selection; uniform bounded generator has no index bias',
    () {
      final random = Random(1516);
      final counts = [0, 0, 0];
      for (var i = 0; i < 12000; i++) {
        final round = IntuitionRound(random: random);
        expect(round.selected, null);
        counts[round.star]++;
        round.select(0);
      }
      for (final count in counts) {
        expect(count, inInclusiveRange(3700, 4300));
      }
    },
  );
  test(
    'bundled coverage: 78 pairs in each tab, 156 distinct Turkish stories, all reverse/self pairs',
    () async {
      final json =
          jsonDecode(
                await File('assets/moon-zodiac-stories-v1.json').readAsString(),
              )
              as Map<String, dynamic>;
      final stories = ZodiacStories.fromJson(json);
      final unique = <String>{};
      for (final a in ZodiacSign.values) {
        for (final b in ZodiacSign.values) {
          for (final kind in StoryKind.values) {
            final text = stories.story(a, b, kind);
            expect(text, stories.story(b, a, kind));
            expect(text.split(RegExp(r'\s+')).length, inInclusiveRange(20, 65));
            expect(text, isNot(matches(r'%|yüzde|kaderiniz|ruh eşiniz')));
            unique.add(text);
          }
        }
      }
      expect(unique, hasLength(156));
      expect(json['pairs'] as Map, hasLength(78));
      final missing = jsonDecode(jsonEncode(json)) as Map<String, dynamic>;
      (missing['pairs'] as Map).remove('pisces:pisces');
      expect(() => ZodiacStories.fromJson(missing), throwsFormatException);
      final duplicate = jsonDecode(jsonEncode(json)) as Map<String, dynamic>;
      duplicate['pairs']['aries:aries']['friendship'] =
          duplicate['pairs']['aries:aries']['relationship'];
      expect(() => ZodiacStories.fromJson(duplicate), throwsFormatException);
    },
  );
}
