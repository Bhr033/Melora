import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../storage/database.dart';

const moods = ['Focus', 'Chill', 'Energetic', 'Sad'];

/// Each mood is an ordinary Jellyfin playlist, so tags follow you to every
/// device.
String moodPlaylistName(String mood) => 'Mood: $mood';

List<String> moodTrackIds(Playlist? playlist) => playlist == null
    ? const []
    : (jsonDecode(playlist.trackIds) as List<dynamic>).cast<String>();

/// Genre or tag words that put a song in a mood without tagging it by hand.
const moodWords = {
  'Focus': ['classical', 'instrumental', 'ambient', 'lo-fi', 'lofi', 'study', 'bgm', 'theme'],
  'Chill': ['chill', 'acoustic', 'jazz', 'melody', 'soft', 'r&b', 'lounge', 'romantic', 'love'],
  'Energetic': ['dance', 'hip hop', 'hip-hop', 'rap', 'rock', 'edm', 'party', 'kuthu', 'gaana', 'mass', 'குத்து'],
  'Sad': ['sad', 'blues', 'heartbreak', 'melancholy', 'sogam', 'broken', 'pain', 'சோக'],
};

bool matchesMood(String mood, Iterable<String> labels) => labels.any(
  (label) => moodWords[mood]!.any(label.toLowerCase().contains),
);

/// Whole words in the title or album, for songs that have no genre.
bool _titleMatches(String mood, Track track) {
  final words = '${track.name} ${track.album}'
      .toLowerCase()
      .split(RegExp(r'[\s\-_|()\[\].,:!]+'))
      .toSet();
  return moodWords[mood]!.any(words.contains);
}

List<String> _labels(Track track) =>
    (jsonDecode(track.labels) as List<dynamic>).cast<String>();

class MoodSection extends ConsumerWidget {
  const MoodSection({required this.tracks, super.key});

  final List<Track> tracks;

  static Playlist? _find(List<Playlist> playlists, String mood) => playlists
      .where((playlist) => playlist.name == moodPlaylistName(mood))
      .firstOrNull;

  void _say(BuildContext context, String text) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _shuffle(
    BuildContext context,
    WidgetRef ref,
    String mood,
    Playlist? playlist,
  ) async {
    final ids = moodTrackIds(playlist).toSet();
    final chosen = tracks
        .where(
          (track) =>
              ids.contains(track.id) ||
              matchesMood(mood, _labels(track)) ||
              _titleMatches(mood, track),
        )
        .toList();
    if (chosen.isEmpty) {
      _say(context, 'No $mood songs found. Play a song, then tag it below.');
      return;
    }
    await ref
        .read(activePlaybackProvider)
        .replaceQueue(chosen, shuffle: true);
  }

  Future<void> _tag(
    BuildContext context,
    WidgetRef ref,
    String mood,
    Playlist? playlist,
  ) async {
    final track = ref.read(activePlaybackProvider).state.track;
    if (track == null) {
      _say(context, 'Play a song first.');
      return;
    }
    if (moodTrackIds(playlist).contains(track.id)) {
      _say(context, 'Already tagged $mood.');
      return;
    }
    final controller = ref.read(appControllerProvider.notifier);
    try {
      if (playlist == null) {
        await controller.createPlaylist(moodPlaylistName(mood), [track.id]);
      } else {
        await controller.addToPlaylist(playlist.id, track.id);
      }
    } catch (error) {
      if (context.mounted) _say(context, 'Could not tag: $error');
      return;
    }
    if (context.mounted) _say(context, 'Tagged "${track.name}" as $mood.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return StreamBuilder<List<Playlist>>(
      stream: ref.watch(playlistsStreamProvider),
      builder: (context, snapshot) {
        final playlists = snapshot.data ?? const <Playlist>[];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mood shuffle',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mood in moods)
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.shuffle),
                      label: Text(mood),
                      onPressed: () => _shuffle(
                        context,
                        ref,
                        mood,
                        _find(playlists, mood),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('Tag the playing song:'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mood in moods)
                    ActionChip(
                      label: Text('+ $mood'),
                      onPressed: () =>
                          _tag(context, ref, mood, _find(playlists, mood)),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
