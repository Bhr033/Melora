import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../services/ytptube/song_link.dart';

typedef SpotifySong = ({String title, String artist});
typedef SpotifyList = ({String name, List<SpotifySong> songs});

/// Spotify's public player shows at most this many songs of a playlist.
const spotifyEmbedLimit = 100;

/// The id in a playlist or album link, with its kind, or null.
({String kind, String id})? spotifyListLink(String input) {
  final uri = Uri.tryParse(firstLink(input) ?? '');
  if (uri == null || uri.host != 'open.spotify.com') return null;
  final parts = uri.pathSegments;
  for (var i = 0; i + 1 < parts.length; i++) {
    if (parts[i] == 'playlist' || parts[i] == 'album') {
      return (kind: parts[i], id: parts[i + 1]);
    }
  }
  return null;
}

String _clean(Object? value) =>
    (value ?? '').toString().replaceAll('\u00a0', ' ').trim();

/// Reads the song names from Spotify's public player page. No audio and no
/// account are involved.
SpotifyList? parseSpotifyEmbed(String html) {
  final match = RegExp(
    r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>',
    dotAll: true,
  ).firstMatch(html);
  if (match == null) return null;
  Map<dynamic, dynamic>? find(Object? node) {
    if (node is Map) {
      if (node['trackList'] is List) return node;
      for (final value in node.values) {
        final found = find(value);
        if (found != null) return found;
      }
    } else if (node is List) {
      for (final value in node) {
        final found = find(value);
        if (found != null) return found;
      }
    }
    return null;
  }

  final Object? data;
  try {
    data = jsonDecode(match.group(1)!);
  } on FormatException {
    return null;
  }
  final entity = find(data);
  if (entity == null) return null;
  final songs = <SpotifySong>[
    for (final row in entity['trackList'] as List)
      if (row is Map && _clean(row['title']).isNotEmpty)
        (title: _clean(row['title']), artist: _clean(row['subtitle'])),
  ];
  if (songs.isEmpty) return null;
  final name = _clean(entity['name'] ?? entity['title']);
  return (name: name.isEmpty ? 'Spotify playlist' : name, songs: songs);
}

Future<SpotifyList?> fetchSpotifyList(String kind, String id) async {
  final response = await http
      .get(Uri.https('open.spotify.com', '/embed/$kind/$id'))
      .timeout(const Duration(seconds: 30));
  if (response.statusCode != 200) return null;
  return parseSpotifyEmbed(utf8.decode(response.bodyBytes));
}

/// A typed list: one "Song - Artist" per line, the artist being optional.
List<SpotifySong> parseSongList(String text) => [
  for (final raw in text.split('\n'))
    if (raw.trim().isNotEmpty) _line(raw.trim()),
];

SpotifySong _line(String line) {
  final text = line.replaceFirst(RegExp(r'^\d+[.)]\s+'), '');
  final cut = text.indexOf(' - ');
  if (cut < 0) return (title: text, artist: '');
  return (
    title: text.substring(0, cut).trim(),
    artist: text.substring(cut + 3).trim(),
  );
}
