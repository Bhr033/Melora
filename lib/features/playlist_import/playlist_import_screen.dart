import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'playlist_import.dart';

/// Copy a Spotify playlist: add the songs you have, download the others.
class PlaylistImportScreen extends ConsumerStatefulWidget {
  const PlaylistImportScreen({super.key});

  @override
  ConsumerState<PlaylistImportScreen> createState() =>
      _PlaylistImportScreenState();
}

class _PlaylistImportScreenState extends ConsumerState<PlaylistImportScreen> {
  final _input = TextEditingController();
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(ref.read(playlistImportProvider).load());
  }

  @override
  void dispose() {
    _input.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final job = ref.watch(playlistImportProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Import playlist')),
      body: ListenableBuilder(
        listenable: job,
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.paddingOf(context).bottom + 180,
          ),
          children: [
            if (job.waiting.isEmpty) ...[
              TextField(
                controller: _input,
                minLines: 1,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'Spotify playlist link, or one song per line',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Playlist name (optional for a link)',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: job.busy
                    ? null
                    : () {
                        FocusScope.of(context).unfocus();
                        unawaited(job.start(_input.text, _name.text));
                      },
                child: const Text('Create playlist'),
              ),
            ] else ...[
              Text(
                '"${job.name}" is waiting for ${job.waiting.length} songs.',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: job.busy ? null : job.finish,
                child: const Text('Add new songs to the playlist'),
              ),
              TextButton(
                onPressed: job.busy ? null : job.forget,
                child: const Text('Stop waiting for these songs'),
              ),
            ],
            if (job.busy) const LinearProgressIndicator(),
            if (job.message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(job.message),
              ),
            for (final song in job.waiting)
              ListTile(
                dense: true,
                leading: Icon(
                  song.sent ? Icons.downloading : Icons.error_outline,
                ),
                title: Text(song.title),
                subtitle: Text(song.artist),
              ),
          ],
        ),
      ),
    );
  }
}
