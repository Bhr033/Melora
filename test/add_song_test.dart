import 'package:flutter_test/flutter_test.dart';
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
}
