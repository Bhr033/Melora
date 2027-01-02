import 'package:flutter_test/flutter_test.dart';
import 'package:spotifin/features/playlist_import/song_match.dart';
import 'package:spotifin/features/playlist_import/spotify_playlist.dart';
import 'package:spotifin/services/ytptube/ytptube_client.dart';
import 'package:spotifin/storage/database.dart';

Track _track(String id, String name, String artist) => Track(
  id: id,
  name: name,
  album: '',
  artist: artist,
  artistItems: '[]',
  labels: '[]',
  durationTicks: 0,
  container: 'opus',
  favorite: false,
  playCount: 0,
);

void main() {
  test('reads a playlist from the Spotify player page', () {
    const html =
        '<script id="__NEXT_DATA__" type="application/json">'
        '{"props":{"entity":{"name":"Drive","trackList":['
        '{"title":"Aeroplane","subtitle":"A,\\u00a0B"}]}}}</script>';
    final list = parseSpotifyEmbed(html)!;
    expect(list.name, 'Drive');
    expect(list.songs.single, (title: 'Aeroplane', artist: 'A, B'));
    expect(
      spotifyListLink('https://open.spotify.com/playlist/abc?si=1'),
      (kind: 'playlist', id: 'abc'),
    );
  });

  test('finds songs already in the library', () {
    final tracks = [
      _track('1', 'Bad Boy (slowed reverb)', 'Leslieex'),
      _track('2', 'Aeroplane Lyric Video | SCENE | Anirudh', 'Sony'),
      _track('3', 'Let Me Love You', 'DJ Snake'),
    ];
    String? find(String title, String artist) =>
        findInLibrary((title: title, artist: artist), tracks)?.id;
    expect(find('Let Me Love You', 'DJ Snake, Justin Bieber'), '3');
    expect(find('Aeroplane (From "Scene")', 'Anirudh'), '2');
    expect(find('Bad Boy', 'Leslieex'), isNull);
    // A renamed song is still found when only the name agrees.
    expect(find('Let Me Love You', 'Someone Else'), '3');
    expect(find('Let Me Go', 'DJ Snake'), isNull);
  });

  test('finds a song named with its singer first', () {
    final tracks = [_track('1', 'Pal Dabba - Aeroplane', 'Unknown artist')];
    expect(
      findInLibrary((title: 'Aeroplane', artist: 'Paal Dabba'), tracks)?.id,
      '1',
    );
  });

  test('typed lines and download names are cleaned', () {
    expect(parseSongList('1. Song - Singer\n\nOther'), [
      (title: 'Song', artist: 'Singer'),
      (title: 'Other', artist: ''),
    ]);
    final options = ytptubeNameOptions('My "Song"', 'A');
    expect(options, contains('--replace-in-metadata title "^.*\$" "My Song"'));
    expect(options, contains('%(meta_artist)s'));
  });
}
