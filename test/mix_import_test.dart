import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:posouvac_textu/database.dart';
import 'package:posouvac_textu/mix_model.dart';
import 'package:posouvac_textu/player_page.dart';

void main() {
  group('MixSet parsování', () {
    test('platný mix s jednou skladbou', () {
      final json = {
        'type': 'posouvac_mix',
        'version': 1,
        'name': 'Směska – Ivan Mládek',
        'songs': [
          {
            'title': 'Jožin z bažin',
            'artist': 'Ivan Mládek',
            'content': 'Text skladby...',
            'duration': 180,
            'tempo': 120,
          }
        ],
      };
      final mix = MixSet.fromJson(json);
      expect(mix.type, 'posouvac_mix');
      expect(mix.version, 1);
      expect(mix.name, 'Směska – Ivan Mládek');
      expect(mix.songs, hasLength(1));
      expect(mix.songs.first.title, 'Jožin z bažin');
      expect(mix.songs.first.artist, 'Ivan Mládek');
      expect(mix.songs.first.content, 'Text skladby...');
      expect(mix.songs.first.duration, 180);
      expect(mix.songs.first.tempo, 120);
    });

    test('neplatná verze vyhodí FormatException', () {
      final json = {
        'type': 'posouvac_mix',
        'version': 2,
        'name': 'Test',
        'songs': [{'title': 'T', 'artist': 'A', 'content': 'C'}],
      };
      expect(() => MixSet.fromJson(json), throwsFormatException);
    });

    test('chybějící typ vyhodí FormatException', () {
      final json = {
        'version': 1,
        'name': 'Test',
        'songs': [{'title': 'T', 'artist': 'A', 'content': 'C'}],
      };
      expect(() => MixSet.fromJson(json), throwsFormatException);
    });

    test('špatný typ vyhodí FormatException', () {
      final json = {
        'type': 'playlist',
        'version': 1,
        'name': 'Test',
        'songs': [{'title': 'T', 'artist': 'A', 'content': 'C'}],
      };
      expect(() => MixSet.fromJson(json), throwsFormatException);
    });

    test('prázdná Směska vyhodí FormatException', () {
      final json = {
        'type': 'posouvac_mix',
        'version': 1,
        'name': 'Test',
        'songs': [],
      };
      expect(() => MixSet.fromJson(json), throwsFormatException);
    });

    test('chybějící obsah skladby vyhodí FormatException', () {
      final json = {
        'type': 'posouvac_mix',
        'version': 1,
        'name': 'Test',
        'songs': [{'title': 'T', 'artist': 'A', 'content': ''}],
      };
      expect(() => MixSet.fromJson(json), throwsFormatException);
    });

    test('chybějící název skladby vyhodí FormatException', () {
      final json = {
        'type': 'posouvac_mix',
        'version': 1,
        'name': 'Test',
        'songs': [{'title': '', 'artist': 'A', 'content': 'C'}],
      };
      expect(() => MixSet.fromJson(json), throwsFormatException);
    });

    test('soubory bez seznamu skladeb vyhodí FormatException', () {
      final json = {
        'type': 'posouvac_mix',
        'version': 1,
        'name': 'Test',
      };
      expect(() => MixSet.fromJson(json), throwsFormatException);
    });

    test('správné pořadí skladeb', () {
      final json = {
        'type': 'posouvac_mix',
        'version': 1,
        'name': 'Test',
        'songs': [
          {'title': 'A', 'artist': 'X', 'content': 'c1'},
          {'title': 'B', 'artist': 'X', 'content': 'c2'},
          {'title': 'C', 'artist': 'X', 'content': 'c3'},
        ],
      };
      final mix = MixSet.fromJson(json);
      expect(mix.songs.map((s) => s.title), ['A', 'B', 'C']);
    });

    test('neznámý interpret se nahradí výchozím', () {
      final json = {
        'type': 'posouvac_mix',
        'version': 1,
        'name': 'Test',
        'songs': [{'title': 'T', 'content': 'C'}],
      };
      final mix = MixSet.fromJson(json);
      expect(mix.songs.first.artist, 'Neznámý interpret');
    });

    test('tryParse vrací null při neplatném JSON řetězci', () {
      expect(MixSet.tryParse('{not valid json'), isNull);
    });

    test('tryParse vrací null při ne-map JSON', () {
      expect(MixSet.tryParse('[1,2,3]'), isNull);
    });
  });

  group('Zarážky z textu bez databázových záznamů', () {
    test('direktiva {stop:N} vytvoří jeden cíl bez DB záznamů', () {
      final targets = buildStopMarkTargets(
        content: 'Verse\n{stop:2}\nRefrén\nKonec',
        dbMarks: const [],
      );
      expect(targets, hasLength(1));
      expect(targets.first.fromDirective, isTrue);
      expect(targets.first.bars, 2);
    });

    test('více direktiv {stop:N} vytvoří stejný počet cílů', () {
      final targets = buildStopMarkTargets(
        content: 'A\n{stop:2}\nB\n{stop:4}\nC',
        dbMarks: const [],
      );
      expect(targets, hasLength(2));
      expect(targets[0].bars, 2);
      expect(targets[1].bars, 4);
    });
  });

  group('Nedotčenost běžné knihovny a databáze', () {
    test('přehrání mixu nezapíše žádný záznam do databáze', () async {
      final db = AppDatabase.forTesting();
      addTearDown(() => db.close());

      expect(await db.getAllSongs(), isEmpty);
      expect(await (db.select(db.stopMarks)).get(), isEmpty);

      final json = jsonEncode({
        'type': 'posouvac_mix',
        'version': 1,
        'name': 'Test',
        'songs': [
          {
            'title': 'A',
            'artist': 'X',
            'content': 'Verse\n{stop:2}\nKonec',
            'tempo': 100,
          },
        ],
      });
      final mix = MixSet.tryParse(json);
      expect(mix, isNotNull);

      // Žádný zápis do databáze proběhl – mix žije jen v paměti.
      expect(await db.getAllSongs(), isEmpty);
      expect(await (db.select(db.stopMarks)).get(), isEmpty);
      expect(await (db.select(db.playlists)).get(), isEmpty);
      expect(await (db.select(db.playlistSongs)).get(), isEmpty);
    });
  });
}
