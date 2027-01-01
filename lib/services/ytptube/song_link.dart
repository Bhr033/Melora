import 'dart:convert';

import 'package:http/http.dart' as http;

enum SongInputKind { search, spotifyTrack, unsupportedSpotify, link }

/// The first web link inside shared text, if there is one.
String? firstLink(String input) =>
    RegExp(r'https?://\S+').firstMatch(input)?.group(0);

SongInputKind classifySongInput(String input) {
  final link = firstLink(input);
  if (link == null) return SongInputKind.search;
  final uri = Uri.tryParse(link);
  final host = uri?.host ?? '';
  if (host == 'open.spotify.com' || host == 'spotify.link') {
    return host == 'spotify.link' || uri!.pathSegments.contains('track')
        ? SongInputKind.spotifyTrack
        : SongInputKind.unsupportedSpotify;
  }
  return SongInputKind.link;
}

/// Builds "title artist" from a Spotify song page. Only the song's name is
/// read; no audio comes from Spotify.
String? spotifyQueryFromHtml(String html) {
  String? meta(String property) {
    final match = RegExp(
      '<meta property="$property" content="([^"]*)"',
    ).firstMatch(html);
    return match?.group(1)?.replaceAll('&amp;', '&').replaceAll('&#x27;', "'");
  }

  final title = meta('og:title');
  if (title == null || title.isEmpty) return null;
  // The description reads "Artist · Album · Song · Year".
  final artist = meta('og:description')?.split('·').first.trim() ?? '';
  return '$title $artist'.trim();
}

Future<String?> spotifyQuery(String link) async {
  final response = await http
      .get(Uri.parse(link))
      .timeout(const Duration(seconds: 20));
  if (response.statusCode != 200) return null;
  return spotifyQueryFromHtml(utf8.decode(response.bodyBytes));
}
