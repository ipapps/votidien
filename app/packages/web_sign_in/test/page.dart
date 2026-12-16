import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Runs [code] in the page, as a script of the page would.
void runInPage(String code) {
  final script = web.HTMLScriptElement()..text = code;
  web.document.head!.append(script);
  script.remove();
}

/// A value of the page, as Dart sees it.
Object? pageValue(String name) {
  return web.window.getProperty<JSAny?>(name.toJS).dartify();
}

/// What the scripts of a test left on `window.seen`.
JSObject get seen => web.window.getProperty<JSObject>('seen'.toJS);

/// One value of [seen], as Dart sees it.
Object? seenValue(String name) => seen.getProperty<JSAny?>(name.toJS).dartify();

/// Calls the function that the code under test gave to a fake script.
JSAny? callBack(JSObject holder, String name, [JSAny? argument]) {
  return holder
      .getProperty<JSFunction>(name.toJS)
      .callAsFunction(null, argument);
}

/// Waits for the next frame of the page.
Future<void> nextFrame() {
  final frame = Completer<void>();
  web.window.requestAnimationFrame(((num _) => frame.complete()).toJS);
  return frame.future;
}

/// Takes [element] out of the page, if it is still there.
void leavePage(web.Element element) => element.remove();
