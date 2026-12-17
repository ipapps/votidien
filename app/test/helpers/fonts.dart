import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _load(String family, String file) async {
  final bytes = File('assets/fonts/$file').readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

/// Anton and Archivo, for a test that measures texts: they are far narrower
/// than the square font of the tests.
Future<void> loadRealFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await _load('Anton', 'Anton-Regular.ttf');
  await _load('Archivo', 'Archivo.ttf');
}
