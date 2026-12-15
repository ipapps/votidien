import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// Puts a picture in the image cache under [url], as if it had already come
/// from the network: widget tests have none. The cache is emptied after the
/// test.
Future<void> cacheNetworkImage(WidgetTester tester, Uri url) async {
  final image = await tester.runAsync(() => createTestImage(cache: false));
  final info = ImageInfo(image: image!);
  final cache = PaintingBinding.instance.imageCache;
  addTearDown(cache.clear);
  cache.putIfAbsent(
    NetworkImage(url.toString()),
    () => OneFrameImageStreamCompleter(SynchronousFuture(info)),
  );
}
