import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The app runs on the iPhone and on the iPad. An iPhone stays upright, and an
/// iPad turns every way, as Apple asks of an app that shares its screen.
void main() {
  test('the app is made for the iPhone and the iPad', () {
    final project = File(
      'ios/Runner.xcodeproj/project.pbxproj',
    ).readAsStringSync();
    final families = RegExp(
      'TARGETED_DEVICE_FAMILY = ([^;]+);',
    ).allMatches(project).map((match) => match.group(1)).toList();

    expect(families, hasLength(3));
    expect(families, everyElement('"1,2"'));
  });

  List<String> orientations(String plist, String key) {
    final list = RegExp(
      '<key>$key</key>\\s*<array>(.*?)</array>',
      dotAll: true,
    ).firstMatch(plist)?.group(1);
    return RegExp(
      '<string>(.*?)</string>',
    ).allMatches(list ?? '').map((match) => match.group(1)!).toList();
  }

  test('an iPhone stays upright, an iPad turns every way', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();

    expect(orientations(plist, 'UISupportedInterfaceOrientations'), [
      'UIInterfaceOrientationPortrait',
    ]);
    expect(
      orientations(plist, 'UISupportedInterfaceOrientations~ipad'),
      unorderedEquals([
        'UIInterfaceOrientationPortrait',
        'UIInterfaceOrientationPortraitUpsideDown',
        'UIInterfaceOrientationLandscapeLeft',
        'UIInterfaceOrientationLandscapeRight',
      ]),
    );
  });
}
