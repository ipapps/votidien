import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:votidien/ui/core/open_link.dart';

import '../../helpers/fake_link_launcher.dart';

void main() {
  test('opens the page in the browser of the phone, out of the app', () async {
    final launcher = FakeLinkLauncher();
    UrlLauncherPlatform.instance = launcher;

    await openLink(Uri.parse('https://example.org/programme'));

    expect(launcher.opened, 'https://example.org/programme');
    expect(launcher.mode, PreferredLaunchMode.externalApplication);
  });

  test('a phone that cannot open the page breaks nothing', () async {
    UrlLauncherPlatform.instance = FakeLinkLauncher()
      ..failure = PlatformException(code: 'ACTIVITY_NOT_FOUND');

    await expectLater(openLink(Uri.parse('https://example.org/')), completes);
  });
}
