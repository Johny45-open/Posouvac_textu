import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:posouvac_textu/database.dart';

void main() {
  test('E4: Dva výskyty stejné písně s nezávislými vlastními stop značkami', () async {
    final db = AppDatabase.forTesting();
    addTearDown(db.close);

    final songId = await db.into(db.songs).insert(SongsCompanion.insert(
      filePath: 'test.txt',
      artist: 'Artist',
      title: 'Song',
    ));

    final plId = await db.createPlaylist('Setlist');
    await db.into(db.playlistSongs).insert(PlaylistSongsCompanion.insert(
      playlistId: plId,
      songId: songId,
      orderIndex: const Value(0),
      occurrenceId: 'occ1',
    ));
    await db.into(db.playlistSongs).insert(PlaylistSongsCompanion.insert(
      playlistId: plId,
      songId: songId,
      orderIndex: const Value(1),
      occurrenceId: 'occ2',
    ));

    final items = await db.getPlaylistSongsWithTempo(plId);
    expect(items.length, 2);

    final id1 = items[0].playlistSongId;
    final id2 = items[1].playlistSongId;

    // Nastavíme odlišné stop značky a override pro výskyty
    await (db.update(db.playlistSongs)..where((t) => t.id.equals(id1))).write(
      const PlaylistSongsCompanion(stopMarksOverride: Value(true)),
    );
    await db.into(db.stopMarks).insert(StopMarksCompanion.insert(
      songId: songId,
      positionRatio: 0,
      durationBars: 3,
      lineIndex: Value(0),
      playlistSongId: Value(id1),
    ));

    await (db.update(db.playlistSongs)..where((t) => t.id.equals(id2))).write(
      const PlaylistSongsCompanion(stopMarksOverride: Value(true)),
    );
    await db.into(db.stopMarks).insert(StopMarksCompanion.insert(
      songId: songId,
      positionRatio: 0,
      durationBars: 5,
      lineIndex: Value(2),
      playlistSongId: Value(id2),
    ));

    final marks1 = await db.getStopMarksForPlaylistSong(id1, songId);
    final marks2 = await db.getStopMarksForPlaylistSong(id2, songId);

    expect(marks1.length, 1);
    expect(marks1.first.durationBars, 3);
    expect(marks1.first.lineIndex, 0);

    expect(marks2.length, 1);
    expect(marks2.first.durationBars, 5);
    expect(marks2.first.lineIndex, 2);
  });

  test('E4: Režimy stopMarksOverride (null, true, false) a fallbacky', () async {
    final db = AppDatabase.forTesting();
    addTearDown(db.close);

    final songId = await db.into(db.songs).insert(SongsCompanion.insert(
      filePath: 'test.txt',
      artist: 'Artist',
      title: 'Song',
    ));

    final plId = await db.createPlaylist('Setlist');
    await db.addSongsToPlaylist(plId, [songId]);
    final items = await db.getPlaylistSongsWithTempo(plId);
    final psId = items[0].playlistSongId;

    // 1. Sdílená stop značka (playlistSongId == NULL)
    await db.into(db.stopMarks).insert(StopMarksCompanion.insert(
      songId: songId,
      positionRatio: 0,
      durationBars: 2,
      lineIndex: Value(0),
    ));

    // A. override == null bez vlastních -> použití sdílených
    var marks = await db.getStopMarksForPlaylistSong(psId, songId);
    expect(marks.length, 1);
    expect(marks.first.durationBars, 2);
    expect(marks.first.playlistSongId, isNull);

    // B. override == null s vlastními -> použití vlastních
    await db.into(db.stopMarks).insert(StopMarksCompanion.insert(
      songId: songId,
      positionRatio: 0,
      durationBars: 4,
      lineIndex: Value(1),
      playlistSongId: Value(psId),
    ));
    marks = await db.getStopMarksForPlaylistSong(psId, songId);
    expect(marks.length, 1);
    expect(marks.first.durationBars, 4);
    expect(marks.first.playlistSongId, psId);

    // C. override == true s prázdným vlastním seznamem -> žádné značky
    await (db.update(db.playlistSongs)..where((t) => t.id.equals(psId))).write(
      const PlaylistSongsCompanion(stopMarksOverride: Value(true)),
    );
    await (db.delete(db.stopMarks)..where((t) => t.playlistSongId.equals(psId))).go();
    marks = await db.getStopMarksForPlaylistSong(psId, songId);
    expect(marks, isEmpty, reason: 'override=true bez vlastních musí vrátit prázdno bez fallbacku');

    // D. override == false -> úplné vypnutí
    await (db.update(db.playlistSongs)..where((t) => t.id.equals(psId))).write(
      const PlaylistSongsCompanion(stopMarksOverride: Value(false)),
    );
    marks = await db.getStopMarksForPlaylistSong(psId, songId);
    expect(marks, isEmpty, reason: 'override=false musí zcela potlačit značky');
  });

  test('E4: JSON round-trip import a export zachovává occurrenceId, stopMarks a stopMarksOverride', () async {
    final db = AppDatabase.forTesting();
    addTearDown(db.close);

    final songId = await db.into(db.songs).insert(SongsCompanion.insert(
      filePath: 'song.txt',
      artist: 'A',
      title: 'T',
    ));

    final plId = await db.createPlaylist('Pl');
    await db.addSongsToPlaylist(plId, [songId]);

    final json1 = await db.exportPlaylistToJson(plId);
    final songsList = (json1['songs'] as List).cast<Map<String, dynamic>>();
    songsList[0]['stopMarksOverride'] = true;
    songsList[0]['stopMarks'] = [{'bars': 3, 'lineIndex': 0, 'lineText': 'Content'}];

    await db.syncPlaylistFromJson(json1);

    final items = await db.getPlaylistSongsWithTempo(plId);
    final marks = await db.getStopMarksForPlaylistSong(items[0].playlistSongId, songId);
    expect(marks.length, 1);
    expect(marks[0].durationBars, 3);

    final json2 = await db.exportPlaylistToJson(plId);
    final songsList2 = (json2['songs'] as List).cast<Map<String, dynamic>>();
    expect(songsList2[0]['stopMarksOverride'], true);
    expect(songsList2[0]['stopMarks'], isNotNull);
    final sm = (songsList2[0]['stopMarks'] as List).cast<Map<String, dynamic>>();
    expect(sm.length, 1);
    expect(sm[0]['bars'], 3);
  });
}
