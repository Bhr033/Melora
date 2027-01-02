import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../storage/database.dart';
import '../common/glass_overlays.dart';
import '../common/playlist_actions.dart';

const moods = ['Focus', 'Chill', 'Energetic', 'Sad'];

/// Each mood is an ordinary Jellyfin playlist, so tags follow you to every
/// device. Moods you create are playlists named the same way.
const _prefix = 'Mood: ';

/// Holds songs that were deliberately given no mood.
const _noMood = 'None';

String moodPlaylistName(String mood) => '$_prefix$mood';

List<String> moodTrackIds(Playlist? playlist) => playlist == null
    ? const []
    : (jsonDecode(playlist.trackIds) as List<dynamic>).cast<String>();

/// The four built-in moods, then the ones you made.
List<String> allMoods(List<Playlist> playlists) => [
  ...moods,
  ...{
    for (final playlist in playlists)
      if (playlist.name.startsWith(_prefix))
        playlist.name.substring(_prefix.length),
  }.where((mood) => mood != _noMood && !moods.contains(mood)),
];

Playlist? _find(List<Playlist> playlists, String mood) => playlists
    .where((playlist) => playlist.name == moodPlaylistName(mood))
    .firstOrNull;

/// What you chose by hand, or null if the song is still tagged automatically.
Set<String>? chosenMoods(String trackId, List<Playlist> playlists) {
  final chosen = {
    for (final playlist in playlists)
      if (playlist.name.startsWith(_prefix) &&
          moodTrackIds(playlist).contains(trackId))
        playlist.name.substring(_prefix.length),
  };
  return chosen.isEmpty ? null : chosen.difference({_noMood});
}

Set<String> autoMoods(Track track) => {
  for (final mood in moods)
    if (matchesMood(mood, _labels(track)) || _titleMatches(mood, track)) mood,
};

/// A choice made by hand always wins over the automatic tag.
Set<String> moodsOf(Track track, List<Playlist> playlists) =>
    chosenMoods(track.id, playlists) ?? autoMoods(track);

/// Genre or tag words that put a song in a mood without tagging it by hand.
const moodWords = {
  'Focus': ['classical', 'instrumental', 'ambient', 'lo-fi', 'lofi', 'study', 'bgm', 'theme', 'flute', 'piano', 'meditation', 'veena'],
  'Chill': ['chill', 'acoustic', 'jazz', 'melody', 'soft', 'r&b', 'lounge', 'romantic', 'love', 'slowed', 'reverb', 'unplugged', 'kadhal', 'kadhale', 'prema', 'pyaar', 'ishq'],
  'Energetic': ['dance', 'hip hop', 'hip-hop', 'rap', 'rock', 'edm', 'party', 'kuthu', 'gaana', 'mass', 'remix', 'beat', 'folk', 'teenmaar', 'குத்து'],
  'Sad': ['sad', 'blues', 'heartbreak', 'melancholy', 'sogam', 'broken', 'pain', 'alone', 'breakup', 'tears', 'judaai', 'dard', 'சோக'],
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

  Future<void> _shuffle(
    BuildContext context,
    WidgetRef ref,
    String mood,
    List<Playlist> playlists,
  ) async {
    final chosen = tracks
        .where((track) => moodsOf(track, playlists).contains(mood))
        .toList();
    if (chosen.isEmpty) {
      _say(context, 'No $mood songs yet. Tap ⋮ on a song, then Change mood.');
      return;
    }
    await ref.read(activePlaybackProvider).replaceQueue(chosen, shuffle: true);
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
                  for (final mood in allMoods(playlists))
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.shuffle),
                      label: Text(mood),
                      onPressed: () =>
                          _shuffle(context, ref, mood, playlists),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Change mood of playing song'),
                    onPressed: () {
                      final track = ref
                          .read(activePlaybackProvider)
                          .state
                          .track;
                      if (track == null) {
                        _say(context, 'Play a song first.');
                        return;
                      }
                      unawaited(changeMood(context, ref, track));
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('New mood'),
                    onPressed: () => unawaited(_newMood(context, ref)),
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

void _say(BuildContext context, String text) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text(text)));

Future<List<Playlist>> _playlists(WidgetRef ref) {
  final database = ref.read(databaseProvider);
  return database.select(database.playlists).get();
}

Future<void> _create(WidgetRef ref, String mood, List<String> ids) async {
  final session = ref.read(appControllerProvider).session;
  if (session == null) throw Exception('Sign in first.');
  await ref
      .read(jellyfinClientProvider)
      .createPlaylistWithId(session, moodPlaylistName(mood), ids);
}

Future<String?> _askName(BuildContext context) async {
  final name = await requestPlaylistName(context, title: 'New mood');
  if (name == null || name == _noMood) return null;
  return name;
}

Future<void> _newMood(BuildContext context, WidgetRef ref) async {
  final name = await _askName(context);
  if (name == null || !context.mounted) return;
  final controller = ref.read(appControllerProvider.notifier);
  try {
    if (allMoods(await _playlists(ref)).contains(name)) return;
    await _create(ref, name, const []);
    await controller.reloadPlaylists();
  } catch (error) {
    if (context.mounted) _say(context, 'Could not create the mood: $error');
    return;
  }
  if (context.mounted) {
    _say(context, '$name added. Tap ⋮ on a song to put it in this mood.');
  }
}

/// Lets you tick the moods of one song.
Future<void> changeMood(
  BuildContext context,
  WidgetRef ref,
  Track track,
) async {
  final playlists = await _playlists(ref);
  if (!context.mounted) return;
  final names = allMoods(playlists);
  final selected = {...moodsOf(track, playlists)};
  final automatic = chosenMoods(track.id, playlists) == null;
  // True saves the ticks; false goes back to the automatic tag.
  final save = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => GlassAlertDialog(
        title: const Text('Change mood'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  automatic ? 'Tagged automatically' : 'Chosen by you',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                for (final mood in names)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(mood),
                    value: selected.contains(mood),
                    onChanged: (ticked) => setState(
                      () => ticked == true
                          ? selected.add(mood)
                          : selected.remove(mood),
                    ),
                  ),
                TextButton.icon(
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('New mood'),
                  onPressed: () async {
                    final name = await _askName(context);
                    if (name == null || !context.mounted) return;
                    setState(() {
                      if (!names.contains(name)) names.add(name);
                      selected.add(name);
                    });
                  },
                ),
                if (!automatic)
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Use automatic tag'),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (save == null || !context.mounted) return;
  final session = ref.read(appControllerProvider).session;
  if (session == null) return;
  final client = ref.read(jellyfinClientProvider);
  final controller = ref.read(appControllerProvider.notifier);
  // With nothing ticked, remember that the song has no mood.
  final wanted = !save
      ? <String>{}
      : selected.isEmpty
      ? {_noMood}
      : selected;
  final messenger = ScaffoldMessenger.of(context);
  try {
    for (final mood in {...names, _noMood, ...wanted}) {
      final playlist = _find(playlists, mood);
      final has = moodTrackIds(playlist).contains(track.id);
      final want = wanted.contains(mood);
      if (want && playlist == null) {
        await client.createPlaylistWithId(
          session,
          moodPlaylistName(mood),
          [track.id],
        );
      } else if (want && !has) {
        await client.addToPlaylist(session, playlist!.id, [track.id]);
      } else if (!want && has) {
        await client.removeFromPlaylist(session, playlist!.id, track.id);
      }
    }
    await controller.reloadPlaylists();
    messenger.showSnackBar(
      SnackBar(content: Text('Mood saved for "${track.name}".')),
    );
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not save the mood: $error')),
    );
  }
}
