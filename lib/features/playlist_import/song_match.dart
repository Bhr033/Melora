import '../../storage/database.dart';
import 'spotify_playlist.dart';

/// Words that make a different recording, so they must agree on both sides.
const _versions = [
  'remix',
  'slowed',
  'reverb',
  'sped',
  'lofi',
  'live',
  'acoustic',
  'instrumental',
  'karaoke',
];

final _separators = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);

String _words(String text) =>
    text.toLowerCase().replaceAll(_separators, ' ').trim();

/// A song name without extras such as (From "Movie") or - Remastered.
String plainTitle(String title) {
  var text = title.toLowerCase().replaceAllMapped(
    RegExp(r'[(\[][^)\]]*[)\]]'),
    (match) => _versions.any(match[0]!.contains) ? match[0]! : ' ',
  );
  text = text.replaceFirst(
    RegExp(r' - (from|remaster|radio edit|single|bonus|original).*$'),
    '',
  );
  return _words(text);
}

bool _contains(String text, String part) =>
    part.isNotEmpty && ' $text '.contains(' $part ');

bool _sameVersion(String a, String b) => _versions.every(
  (word) => _contains(a, word) == _contains(b, word),
);

/// The library song that is this Spotify song, or null if it is not there.
Track? findInLibrary(SpotifySong wanted, List<Track> tracks) {
  final title = plainTitle(wanted.title);
  if (title.isEmpty) return null;
  final artists = wanted.artist
      .split(RegExp(r'[,;&]'))
      .map(_words)
      .where((name) => name.isNotEmpty)
      .toList();
  Track? loose;
  Track? sameName;
  for (final track in tracks) {
    final name = _words(track.name);
    final credit = _words(track.artist);
    if (!_sameVersion(_words(wanted.title), name)) continue;
    final sameArtist = artists.any(
      (artist) => _contains(credit, artist) || _contains(name, artist),
    );
    // "Singer - Song" and "Song - Singer" both count as the song's name.
    final parts = track.name.split(RegExp(r' [-–] '));
    if (plainTitle(track.name) == title ||
        parts.any((part) => plainTitle(part) == title)) {
      if (artists.isEmpty || sameArtist) return track;
      // The singer may be missing, or be the name of a music label.
      sameName ??= track;
    }
    // Long video names such as "Song | Movie | Artist".
    if (sameArtist && _contains(name, title)) loose ??= track;
  }
  return loose ?? sameName;
}
