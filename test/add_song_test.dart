import 'package:flutter_test/flutter_test.dart';
import 'package:spotifin/features/mood/mood_section.dart';
import 'package:spotifin/storage/database.dart';
import 'package:spotifin/services/jellyfin/jellyfin_client.dart';
import 'package:spotifin/services/ytptube/song_link.dart';
import 'package:spotifin/services/ytptube/ytptube_client.dart';

void main() {
  test('tells links and searches apart', () {
    expect(classifySongInput('tum hi ho'), SongInputKind.search);
    expect(
      classifySongInput('https://open.spotify.com/intl-de/track/abc?si=1'),
      SongInputKind.spotifyTrack,
    );
    expect(
      classifySongInput('https://open.spotify.com/playlist/abc'),
      SongInputKind.unsupportedSpotify,
    );
    expect(
      classifySongInput('https://www.instagram.com/reel/abc/'),
      SongInputKind.link,
    );
  });

  test('allows plain http only on private networks', () {
    expect(isPrivateHost('192.168.29.144'), isTrue);
    expect(isPrivateHost('100.101.5.9'), isTrue);
    expect(isPrivateHost('example.com'), isFalse);
    expect(isPrivateHost('8.8.8.8'), isFalse);
  });

  test('sorts songs into moods by genre', () {
    expect(matchesMood('Energetic', ['Hip Hop']), isTrue);
    expect(matchesMood('Sad', ['Telugu']), isFalse);
  });

  test('reads a Spotify song name', () {
    const html =
        '<meta property="og:title" content="Song &amp; Dance"/>'
        '<meta property="og:description" content="Artist · Album · Song"/>';
    expect(spotifyQueryFromHtml(html), 'Song & Dance Artist');
  });

  test('puts official channels first', () {
    const fan = SongResult(title: 'a', channel: 'Fan', url: 'u1');
    const topic = SongResult(title: 'a', channel: 'X - Topic', url: 'u2');
    expect(officialFirst([fan, topic]).first, topic);
  });

  test('editing a song keeps artists Jellyfin has no page for', () {
    final item = <String, dynamic>{
      'Artists': ['Sid Sriram', 'Thaman S'],
      'ArtistItems': <dynamic>[],
      'AlbumArtist': 'Thaman S',
      'AlbumArtists': <dynamic>[],
    };
    keepArtists(item);
    expect(item['ArtistItems'], [
      {'Name': 'Sid Sriram'},
      {'Name': 'Thaman S'},
    ]);
    expect(item['AlbumArtists'], [
      {'Name': 'Thaman S'},
    ]);
  });

  test('a mood chosen by hand replaces the automatic one', () {
    const playlists = [
      Playlist(id: 'a', name: 'Mood: Gym', trackIds: '["1"]'),
      Playlist(id: 'b', name: 'Mood: None', trackIds: '["2"]'),
    ];
    expect(allMoods(playlists), [...moods, 'Gym']);
    expect(chosenMoods('1', playlists), {'Gym'});
    expect(chosenMoods('2', playlists), isEmpty);
    expect(chosenMoods('3', playlists), isNull);
  });
}
