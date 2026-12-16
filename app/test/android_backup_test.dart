import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The storage of the app is ciphered with a key of this phone, which no
/// backup carries: a copy would be unreadable elsewhere, and it holds an
/// opinion. Nothing of the app leaves the phone.
void main() {
  const main = 'android/app/src/main';

  test('Android backs up nothing of the app', () {
    final manifest = File('$main/AndroidManifest.xml').readAsStringSync();

    expect(manifest, contains('android:allowBackup="false"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
  });

  test('nor gives it to a new phone, from Android 12 on', () {
    final rules = File(
      '$main/res/xml/data_extraction_rules.xml',
    ).readAsStringSync();

    for (final way in ['cloud-backup', 'device-transfer']) {
      final part = RegExp('<$way>(.*?)</$way>', dotAll: true);
      final excluded = part.firstMatch(rules)?.group(1) ?? '';
      for (final domain in [
        'root',
        'file',
        'database',
        'sharedpref',
        'external',
      ]) {
        expect(excluded, contains('<exclude domain="$domain" path="." />'));
      }
    }
  });
}
