import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../app/providers.dart';
import '../../services/jellyfin/session.dart';
import '../../services/ytptube/ytptube_client.dart';
import '../../storage/database.dart';
import 'song_match.dart';
import 'spotify_playlist.dart';

/// A song that still has to reach the playlist.
class WaitingSong {
  WaitingSong(this.title, this.artist, {this.sent = false});

  final String title;
  final String artist;

  /// Whether the server has been asked to download it.
  bool sent;

  Map<String, Object> toJson() => {'t': title, 'a': artist, 's': sent};

  static WaitingSong fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return WaitingSong(
      map['t'] as String,
      map['a'] as String,
      sent: map['s'] as bool,
    );
  }
}

/// Lives outside the screen, so pressing Back does not stop the work.
final playlistImportProvider = Provider<PlaylistImport>(PlaylistImport.new);

class PlaylistImport extends ChangeNotifier {
  PlaylistImport(this._ref);

  static const _storage = FlutterSecureStorage();
  final Ref _ref;

  bool busy = false;
  String message = '';
  String name = '';
  String? _playlistId;
  List<WaitingSong> waiting = [];

  JellyfinSession? get _session => _ref.read(appControllerProvider).session;

  String? get _key {
    final session = _session;
    return session == null
        ? null
        : 'playlist_import.${session.serverId}.${session.userId}';
  }

  Future<void> load() async {
    if (busy) return;
    final key = _key;
    final saved = key == null ? null : await _storage.read(key: key);
    if (busy) return;
    _playlistId = null;
    waiting = [];
    name = '';
    if (saved != null) {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      _playlistId = json['id'] as String;
      name = json['name'] as String;
      waiting = (json['songs'] as List).map(WaitingSong.fromJson).toList();
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final key = _key;
    if (key == null) return;
    if (waiting.isEmpty) {
      await _storage.delete(key: key);
    } else {
      await _storage.write(
        key: key,
        value: jsonEncode({
          'id': _playlistId,
          'name': name,
          'songs': waiting,
        }),
      );
    }
  }

  Future<void> forget() async {
    if (busy) return;
    waiting = [];
    message = '';
    await _save();
    notifyListeners();
  }

  void _say(String text) {
    message = text;
    notifyListeners();
  }

  Future<void> _run(Future<void> Function(JellyfinSession session) work) async {
    final session = _session;
    if (busy || session == null) return;
    busy = true;
    _say('Starting...');
    try {
      await work(session);
    } catch (error) {
      _say('That did not work: $error');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// [input] is a Spotify playlist link, or a list with one song per line.
  Future<void> start(String input, String typedName) => _run((session) async {
    var songs = <SpotifySong>[];
    var title = typedName.trim();
    final link = spotifyListLink(input);
    if (link != null) {
      _say('Reading the Spotify playlist...');
      final list = await fetchSpotifyList(link.kind, link.id);
      if (list == null) {
        _say(
          'Could not read that playlist. In Spotify make it public, or type '
          'the songs below, one per line.',
        );
        return;
      }
      songs = list.songs;
      if (title.isEmpty) title = list.name;
    } else if (input.contains('spotify.')) {
      _say(
        'Use the full playlist link. It starts with '
        'https://open.spotify.com/playlist/',
      );
      return;
    } else {
      songs = parseSongList(input);
    }
    if (songs.isEmpty) {
      _say('Paste a playlist link or a list of songs first.');
      return;
    }
    if (title.isEmpty) {
      _say('Type a name for the playlist.');
      return;
    }

    _say('Checking which songs you already have...');
    final library = await _library();
    final have = <String>{};
    final missing = <WaitingSong>[];
    for (final song in songs) {
      final track = findInLibrary(song, library);
      if (track != null) {
        have.add(track.id);
      } else {
        missing.add(WaitingSong(song.title, song.artist));
      }
    }
    _playlistId = await _ref
        .read(jellyfinClientProvider)
        .createPlaylistWithId(session, title, have.toList());
    name = title;
    waiting = missing;
    await _save();
    await _ref.read(appControllerProvider.notifier).refresh(force: true);

    final found = '${have.length} songs you already had were added.';
    final note = link != null && songs.length >= spotifyEmbedLimit
        ? ' Spotify only shares the first $spotifyEmbedLimit songs.'
        : '';
    if (missing.isEmpty) {
      _say('Playlist "$title" is ready. $found$note');
      return;
    }
    final problem = await _download();
    _say('$found ${problem ?? _after}$note');
  });

  static const _after =
      'The new songs are downloading on your server. Wait for them to finish, '
      'then tap "Add new songs to the playlist".';

  /// Asks the server for every waiting song. Returns a problem, if any.
  Future<String?> _download() async {
    final address = await _storage.read(key: 'ytptube_address');
    if (address == null || address.isEmpty) {
      return 'To download the rest, first fill in Server settings on the Add '
          'song screen, then come back.';
    }
    final client = YtptubeClient(
      address: address,
      apiKey: await _storage.read(key: 'ytptube_api_key') ?? '',
      folder: await _storage.read(key: 'ytptube_folder') ?? '',
    );
    final todo = waiting.where((song) => !song.sent).toList();
    var failed = 0;
    var errorsInARow = 0;
    for (var i = 0; i < todo.length; i++) {
      final song = todo[i];
      _say('Downloading ${i + 1} of ${todo.length}: ${song.title}');
      try {
        final found = await client.search(
          '${song.title} ${song.artist}'.trim(),
        );
        if (found.isEmpty) throw Exception('Nothing found');
        await client.download(
          found.first.url,
          channel: found.first.channel,
          title: song.title,
          artist: song.artist,
        );
        song.sent = true;
        errorsInARow = 0;
        await _save();
      } catch (_) {
        failed++;
        if (++errorsInARow == 3) {
          return 'Stopped after 3 errors. Check your server, then tap "Add new '
              'songs to the playlist" to try again.';
        }
      }
    }
    return failed == 0
        ? null
        : '$failed songs could not be downloaded. Tap "Add new songs to the '
              'playlist" later to try them again.';
  }

  /// Puts songs that have arrived into the playlist.
  Future<void> finish() => _run((session) async {
    final client = _ref.read(jellyfinClientProvider);
    _say('Looking for the new songs...');
    // Only an admin may ask for a scan; others wait for the server's own.
    try {
      await client.scanLibrary(session);
      await Future<void>.delayed(const Duration(seconds: 20));
    } catch (_) {}
    final library = await _library();
    final ids = <String>{};
    final still = <WaitingSong>[];
    for (final song in waiting) {
      final track = findInLibrary((
        title: song.title,
        artist: song.artist,
      ), library);
      if (track != null) {
        ids.add(track.id);
      } else {
        still.add(song);
      }
    }
    if (ids.isNotEmpty) {
      await client.addToPlaylist(session, _playlistId!, ids.toList());
    }
    waiting = still;
    await _save();
    await _ref.read(appControllerProvider.notifier).refresh(force: true);
    if (still.isEmpty) {
      _say('Done. ${ids.length} new songs added to "$name".');
      return;
    }
    final problem = still.any((song) => !song.sent) ? await _download() : null;
    _say(
      '${ids.length} songs added. ${waiting.length} not in your library yet. '
      '${problem ?? 'Wait a little, then tap the button again.'}',
    );
  });

  Future<List<Track>> _library() async {
    await _ref.read(appControllerProvider.notifier).refresh(force: true);
    return _ref.read(databaseProvider).allTracksByDateAdded();
  }
}
