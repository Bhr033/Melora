import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../services/ytptube/song_link.dart';
import '../../services/ytptube/ytptube_client.dart';
import '../playlist_import/playlist_import_screen.dart';

const _addressKey = 'ytptube_address';
const _apiKeyKey = 'ytptube_api_key';
const _folderKey = 'ytptube_folder';

/// Search by name or paste a link; the server phone downloads the audio.
class AddSongScreen extends StatefulWidget {
  const AddSongScreen({super.key});

  @override
  State<AddSongScreen> createState() => _AddSongScreenState();
}

class _AddSongScreenState extends State<AddSongScreen> {
  static const _storage = FlutterSecureStorage();
  final _address = TextEditingController();
  final _apiKey = TextEditingController();
  final _folder = TextEditingController();
  final _input = TextEditingController();
  List<SongResult> _results = const [];
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final address = await _storage.read(key: _addressKey);
    final apiKey = await _storage.read(key: _apiKeyKey);
    final folder = await _storage.read(key: _folderKey);
    if (!mounted) return;
    setState(() {
      _folder.text = folder ?? '';
      _address.text = address ?? '';
      _apiKey.text = apiKey ?? '';
    });
  }

  @override
  void dispose() {
    _address.dispose();
    _apiKey.dispose();
    _input.dispose();
    _folder.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String?> Function(YtptubeClient client) task) async {
    if (_address.text.trim().isEmpty) {
      setState(() => _message = 'First fill in the server settings below.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    String? message;
    try {
      await _storage.write(key: _addressKey, value: _address.text.trim());
      await _storage.write(key: _apiKeyKey, value: _apiKey.text.trim());
      await _storage.write(key: _folderKey, value: _folder.text.trim());
      message = await task(
        YtptubeClient(
          address: _address.text,
          apiKey: _apiKey.text,
          folder: _folder.text,
        ),
      );
    } catch (error) {
      message = 'That did not work: $error';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
    });
  }

  Future<void> _submit() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _results = const []);
    final lines = text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.length > 1) return _downloadList(lines);
    await _run((client) async {
      switch (classifySongInput(text)) {
        case SongInputKind.link:
          await client.download(firstLink(text)!);
          return _sent;
        case SongInputKind.unsupportedSpotify:
          return 'Paste a link to one Spotify song, not a playlist or album.';
        case SongInputKind.spotifyTrack:
          final query = await spotifyQuery(firstLink(text)!);
          if (query == null) {
            return 'Could not read that Spotify link. Type the song name.';
          }
          return _search(client, query);
        case SongInputKind.search:
          return _search(client, text);
      }
    });
  }

  /// One song per line. Finished lines leave the box, so pressing the button
  /// again carries on with whatever is left.
  Future<void> _downloadList(List<String> lines) => _run((client) async {
    final left = [...lines];
    final failed = <String>[];
    var errorsInARow = 0;
    for (var index = 0; index < lines.length; index++) {
      if (!mounted) break;
      final line = lines[index];
      setState(() => _message = 'Song ${index + 1} of ${lines.length}: $line');
      try {
        final kind = classifySongInput(line);
        if (kind == SongInputKind.link) {
          await client.download(firstLink(line)!);
        } else {
          final query = kind == SongInputKind.spotifyTrack
              ? await spotifyQuery(firstLink(line)!)
              : line.replaceAll('\t', ' ');
          if (query == null || kind == SongInputKind.unsupportedSpotify) {
            throw Exception('Unreadable line');
          }
          final found = await client.search(query);
          if (found.isEmpty) throw Exception('Nothing found');
          await client.download(
            found.first.url,
            channel: found.first.channel,
          );
        }
        errorsInARow = 0;
        left.remove(line);
        if (mounted) _input.text = left.join('\n');
      } catch (_) {
        failed.add(line);
        // The server is probably unreachable, so do not try the rest.
        if (++errorsInARow == 3) {
          return 'Stopped after 3 errors. Check the server, then try again.';
        }
      }
    }
    return failed.isEmpty
        ? 'All ${lines.length} songs were sent to your server.'
        : '${failed.length} failed. They are still in the box to retry.';
  });

  static const _sent =
      'Sent to your server. After it downloads, scan the library in '
      'Jellyfin, then pull down to refresh here.';

  Future<String?> _search(YtptubeClient client, String query) async {
    final results = await client.search(query);
    if (mounted) setState(() => _results = results);
    return results.isEmpty ? 'Nothing found.' : 'Tap the right one.';
  }

  Future<void> _choose(SongResult result) => _run((client) async {
    await client.download(result.url, channel: result.channel);
    return _sent;
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Add song')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.playlist_add_rounded),
          label: const Text('Import a Spotify playlist'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const PlaylistImportScreen(),
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _input,
          textInputAction: TextInputAction.newline,
          minLines: 1,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Song name, link, or a list (one song per line)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: const Text('Find or download'),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_message case final message?)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(message),
          ),
        for (final result in _results)
          ListTile(
            leading: Icon(
              result.looksOfficial ? Icons.verified : Icons.music_note,
            ),
            title: Text(result.title),
            subtitle: Text('${result.channel}  ${result.length}'),
            trailing: const Icon(Icons.download),
            onTap: _busy ? null : () => _choose(result),
          ),
        const Text('Only save audio you have permission to download.'),
        ExpansionTile(
          title: const Text('Server settings'),
          children: [
            TextField(
              controller: _address,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'YTPTube address, e.g. http://100.x.x.x:8480',
              ),
            ),
            TextField(
              controller: _apiKey,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'YTPTube API key'),
            ),
            TextField(
              controller: _folder,
              decoration: const InputDecoration(
                labelText: 'Download folder, e.g. Music-Friend',
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
