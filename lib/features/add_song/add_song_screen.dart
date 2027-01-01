import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../services/ytptube/song_link.dart';
import '../../services/ytptube/ytptube_client.dart';

const _addressKey = 'ytptube_address';
const _apiKeyKey = 'ytptube_api_key';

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
    if (!mounted) return;
    setState(() {
      _address.text = address ?? '';
      _apiKey.text = apiKey ?? '';
    });
  }

  @override
  void dispose() {
    _address.dispose();
    _apiKey.dispose();
    _input.dispose();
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
      message = await task(
        YtptubeClient(address: _address.text, apiKey: _apiKey.text),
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
        TextField(
          controller: _input,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            labelText: 'Song name, or YouTube / Spotify / Instagram link',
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
          ],
        ),
      ],
    ),
  );
}
