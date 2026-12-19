import 'dart:convert';

/// Jedna skladba v dočasné frontě Směsky. Nenavazuje na žádný databázový záznam.
class MixSong {
  final String title;
  final String artist;
  final String content;
  final int? duration;
  final double? tempo;

  MixSong({
    required this.title,
    required this.artist,
    required this.content,
    this.duration,
    this.tempo,
  });

  factory MixSong.fromJson(Map<String, dynamic> json) {
    final title = (json['title'] ?? '').toString().trim();
    final artist = (json['artist'] ?? '').toString().trim();
    final content = (json['content'] ?? '').toString();

    if (title.isEmpty) {
      throw FormatException('Skladba v Směsce chybí název (title).');
    }
    if (content.isEmpty) {
      throw FormatException('Skladba "$title" chybí obsah (content).');
    }

    int? duration;
    if (json.containsKey('duration') && json['duration'] != null) {
      duration = int.tryParse(json['duration'].toString());
    }

    double? tempo;
    if (json.containsKey('tempo') && json['tempo'] != null) {
      tempo = double.tryParse(json['tempo'].toString());
    }

    return MixSong(
      title: title,
      artist: artist.isEmpty ? 'Neznámý interpret' : artist,
      content: content,
      duration: duration,
      tempo: tempo,
    );
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'artist': artist,
    'content': content,
    if (duration != null) 'duration': duration,
    if (tempo != null) 'tempo': tempo,
  };
}

/// Celá Směska načtená ze souboru .mix.json. Žádný trvalý úložiště.
class MixSet {
  final String type;
  final int version;
  final String name;
  final List<MixSong> songs;

  const MixSet({
    required this.type,
    required this.version,
    required this.name,
    required this.songs,
  });

  factory MixSet.fromJson(Map<String, dynamic> json) {
    final type = (json['type'] ?? '').toString().trim();
    if (type != 'posouvac_mix') {
      throw FormatException('Neplatný typ souboru. Očekáváno "posouvac_mix".');
    }

    final versionRaw = json['version'];
    if (versionRaw == null) {
      throw FormatException('Chybí verze souboru Směsky.');
    }
    final version = int.tryParse(versionRaw.toString());
    if (version == null || version != 1) {
      throw FormatException('Nepodporovaná verze Směsky. Očekáváno verze 1.');
    }

    final name = (json['name'] ?? '').toString().trim();
    if (name.isEmpty) {
      throw FormatException('Chybí název Směsky.');
    }

    final rawSongs = json['songs'];
    if (rawSongs == null || rawSongs is! List) {
      throw FormatException('Chybí seznam skladeb (songs).');
    }
    if (rawSongs.isEmpty) {
      throw FormatException('Směska je prázdná, nelze spustit.');
    }

    final songs = <MixSong>[];
    for (var i = 0; i < rawSongs.length; i++) {
      final item = rawSongs[i];
      if (item is! Map) {
        throw FormatException('Skladba na indexu $i má neplatný formát.');
      }
      songs.add(MixSong.fromJson(Map<String, dynamic>.from(item)));
    }

    return MixSet(
      type: type,
      version: version,
      name: name,
      songs: songs,
    );
  }

  static MixSet? tryParse(String jsonText) {
    try {
      final decoded = jsonDecode(jsonText);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return MixSet.fromJson(decoded);
    } on FormatException {
      return null;
    } catch (_) {
      return null;
    }
  }
}
