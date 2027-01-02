import 'dart:convert';

import 'package:http/http.dart' as http;

/// A search result returned by YTPTube (yt-dlp).
class SongResult {
  const SongResult({
    required this.title,
    required this.channel,
    required this.url,
    this.seconds,
  });

  final String title;
  final String channel;
  final String url;
  final int? seconds;

  /// YouTube's auto-generated "Artist - Topic" channels and official channels.
  bool get looksOfficial {
    final name = channel.toLowerCase();
    return name.endsWith(' - topic') ||
        name.endsWith('vevo') ||
        name.contains('official');
  }

  String get length {
    final total = seconds;
    if (total == null) return '';
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  static SongResult? fromJson(Object? json) {
    if (json is! Map) return null;
    var url = (json['webpage_url'] ?? json['url'] ?? '').toString();
    final id = (json['id'] ?? '').toString();
    if (!url.startsWith('http')) {
      if (id.isEmpty) return null;
      url = 'https://www.youtube.com/watch?v=$id';
    }
    final duration = json['duration'];
    return SongResult(
      title: (json['title'] ?? 'Unknown title').toString(),
      channel: (json['channel'] ?? json['uploader'] ?? 'Unknown channel')
          .toString(),
      url: url,
      seconds: duration is num ? duration.round() : null,
    );
  }
}

/// Official-looking results first, otherwise keeping YouTube's order.
List<SongResult> officialFirst(List<SongResult> results) => [
  ...results.where((result) => result.looksOfficial),
  ...results.where((result) => !result.looksOfficial),
];

/// Best available audio, without converting to MP3, with its cover picture.
const ytptubeAudioOptions =
    '-f bestaudio/best -x --embed-metadata '
    '--embed-thumbnail --convert-thumbnails jpg';

/// Saregama videos open with an intro, so their first 5 seconds are cut off.
String ytptubeOptionsFor(String channel) =>
    channel.trim().toLowerCase().startsWith('saregama')
    ? '$ytptubeAudioOptions --download-sections "*5-inf"'
    : ytptubeAudioOptions;

/// Saves the file under a known name and singer, so it can be found again.
String ytptubeNameOptions(String title, String artist) {
  String safe(String value) =>
      value.replaceAll(RegExp(r'["\\%\r\n]'), '').trim();
  return [
    if (safe(title).isNotEmpty) ...[
      '--replace-in-metadata title "^.*\$" "${safe(title)}"',
      '--parse-metadata "title:%(meta_title)s"',
    ],
    if (safe(artist).isNotEmpty) ...[
      '--replace-in-metadata uploader "^.*\$" "${safe(artist)}"',
      '--parse-metadata "uploader:%(meta_artist)s"',
    ],
  ].join(' ');
}

/// Channel name of a pasted YouTube link, or empty if it cannot be read.
Future<String> _youtubeChannel(String url) async {
  final host = Uri.tryParse(url)?.host ?? '';
  if (!host.endsWith('youtube.com') && host != 'youtu.be') return '';
  try {
    final response = await http
        .get(
          Uri.https('www.youtube.com', '/oembed', {
            'url': url,
            'format': 'json',
          }),
        )
        .timeout(const Duration(seconds: 10));
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    return (body as Map)['author_name'].toString();
  } catch (_) {
    return '';
  }
}

class YtptubeClient {
  YtptubeClient({
    required String address,
    required this.apiKey,
    this.folder = '',
  })
    : base = Uri.parse(_normalize(address));

  final Uri base;
  final String apiKey;

  /// Subfolder of the server's download folder; empty means the default.
  final String folder;

  static String _normalize(String address) {
    var value = address.trim();
    if (!value.startsWith('http')) value = 'http://$value';
    return value.endsWith('/') ? value : '$value/';
  }

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (apiKey.trim().isNotEmpty) 'Authorization': 'Bearer ${apiKey.trim()}',
  };

  Future<List<SongResult>> search(String query) async {
    final uri = base
        .resolve('api/yt-dlp/url/info')
        .replace(
          queryParameters: {'url': 'ytsearch8:$query', 'entries': 'true'},
        );
    final response = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 60));
    _check(response);
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final entries = body is Map ? body['entries'] : null;
    if (entries is! List) return const [];
    return officialFirst(
      entries.map(SongResult.fromJson).whereType<SongResult>().toList(),
    );
  }

  Future<void> download(
    String url, {
    String? channel,
    String title = '',
    String artist = '',
  }) async {
    final options = [
      ytptubeOptionsFor(channel ?? await _youtubeChannel(url)),
      ytptubeNameOptions(title, artist),
    ].join(' ').trim();
    final response = await http
        .post(
          base.resolve('api/history'),
          headers: _headers,
          body: jsonEncode({
            'url': url,
            'cli': options,
            if (folder.trim().isNotEmpty) 'folder': folder.trim(),
          }),
        )
        .timeout(const Duration(seconds: 30));
    _check(response);
  }

  void _check(http.Response response) {
    // Any 2xx is success: adding a download can answer 202 "Accepted".
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw Exception('YTPTube rejected the key. Check it in the settings.');
    }
    throw Exception('YTPTube error ${response.statusCode}.');
  }
}
