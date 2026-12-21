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
}
