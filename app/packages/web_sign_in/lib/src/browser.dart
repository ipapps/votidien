import 'dart:async';
import 'dart:js_interop';

import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;
import 'package:web_sign_in/src/apple_window_closed.dart';

const _scriptTimeout = Duration(seconds: 15);

/// What Apple answers when the person gives up.
const _closed = {'popup_closed_by_user', 'user_cancelled_authorize'};

final _loading = <String, Future<void>>{};

/// Adds a script to the page, once. A script that failed can be asked again.
Future<void> loadScript(String url) {
  return _loading[url] ??= _addScript(url).onError<Object>((error, stack) {
    unawaited(_loading.remove(url));
    Error.throwWithStackTrace(error, stack);
  });
}

Future<void> _addScript(String url) async {
  final script = web.HTMLScriptElement()
    ..src = url
    ..async = true;
  final done = Completer<void>();
  script
    ..onload = (() {
      if (!done.isCompleted) done.complete();
    }).toJS
    ..onerror = (() {
      if (!done.isCompleted) done.completeError(StateError('Refused: $url'));
    }).toJS;
  web.document.head!.append(script);
  await done.future.timeout(_scriptTimeout);
}

@JS('AppleID.auth.init')
external void _appleInit(JSAny config);

@JS('AppleID.auth.signIn')
external _ApplePromise _appleSignIn();

extension type _ApplePromise._(JSObject _) implements JSObject {
  external JSAny? then(JSFunction onAnswer, JSFunction onError);
}

extension type _AppleAnswer._(JSObject _) implements JSObject {
  external _AppleAuthorization get authorization;
}

extension type _AppleAuthorization._(JSObject _) implements JSObject {
  @JS('id_token')
  external String get idToken;
}

/// Opens the window of Apple, whose script must already be there: a browser
/// blocks a window that comes too long after the touch. No scope is asked, so
/// Apple sends neither email nor name.
///
/// Throws [AppleWindowClosed] if the person gives up.
Future<String> askAppleToken({
  required String clientId,
  required Uri returnUrl,
  required String nonce,
}) {
  _appleInit(
    {
      'clientId': clientId,
      'scope': '',
      'redirectURI': returnUrl.toString(),
      'nonce': nonce,
      'usePopup': true,
    }.jsify()!,
  );
  final token = Completer<String>();
  _appleSignIn().then(
    ((_AppleAnswer answer) {
      token.complete(answer.authorization.idToken);
    }).toJS,
    ((JSAny? error) {
      final reason = switch (error.dartify()) {
        {'error': final String code} => code,
        _ => 'unknown',
      };
      token.completeError(
        _closed.contains(reason)
            ? const AppleWindowClosed()
            : StateError('Apple refused: $reason'),
      );
    }).toJS,
  );
  return token.future;
}

/// Tells the page that shows this one in a frame, on the same site, whether
/// its visitor has a vote to cast.
void tellFrame({required bool canVote}) {
  web.window.parent?.postMessage(
    {'canVote': canVote}.jsify(),
    web.window.location.origin.toJS,
  );
}

/// Sends the cookie of the voting server, which no script can read.
http.Client cookieClient() => BrowserClient()..withCredentials = true;
