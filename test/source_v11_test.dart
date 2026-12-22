import 'package:ai_find_base/screens/ios_search_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Facebook post links only', () {
    for (final host in ['www.facebook.com','facebook.com','m.facebook.com']) {
      expect(isPostLink(Uri.parse('https://$host/61581834453284/posts/100-promotion-base-layout-th-19base-link/122151546315061148/')), isTrue);
    }
    for (final url in [
      'http://www.facebook.com/page/posts/1',
      'https://facebook.com.evil.example/page/posts/1',
      'https://example.com@www.facebook.com/page/posts/1',
      'https://www.facebook.com:444/page/posts/1',
      'https://www.facebook.com/page/posts/',
      'https://www.facebook.com/l.php?u=https://example.com',
      'https://link.clashofclans.com/en/?action=OpenLayout',
    ]) {
      expect(isPostLink(Uri.parse(url)), isFalse);
    }
  });
  test('Supported external sources and blocked URLs', () {
    for (final url in [
      'https://clash-bases.com/base/th18-trophy-base-282e5d7d82b9c45e',
      'https://www.reddit.com/r/COC/comments/1vcisw7/title/',
      'https://www.youtube.com/watch?v=abcdefghijk',
      'https://www.instagram.com/p/x123/',
      'https://pinterest.com/pin/123/',
      'https://www.facebook.com/page/posts/123/',
    ]) {
      expect(isSourceLink(Uri.parse(url)), isTrue, reason: url);
    }
    for (final url in [
      'https://clash-bases.com.evil.example/base/test',
      'https://name@clash-bases.com/base/test',
      'http://clash-bases.com/base/test',
      'https://reddit.com:444/comments/abc',
      'https://www.facebook.com/l.php?u=https://example.com',
      'https://link.clashofclans.com/en/?action=OpenLayout',
    ]) {
      expect(isSourceLink(Uri.parse(url)), isFalse, reason: url);
    }
  });
}
