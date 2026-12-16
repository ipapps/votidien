@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/browser_client.dart';
import 'package:web/web.dart' as web;
import 'package:web_sign_in/web_sign_in.dart';

import '../page.dart';

/// A script that counts how many times the page ran it.
String counting(String name) {
  return 'data:text/javascript,window.$name=(window.$name||0)+1';
}

int scriptsOf(String url) {
  return web.document.querySelectorAll('script[src="$url"]').length;
}

void main() {
  group('a script', () {
    test('joins the page once', () async {
      final url = counting('once');

      final first = loadScript(url);
      final second = loadScript(url);
      await first;

      expect(identical(first, second), isTrue);
      expect(scriptsOf(url), 1);
      expect(pageValue('once'), 1);
    });

    test('loads by itself, without blocking the page', () async {
      final url = counting('alone');

      await loadScript(url);

      final script =
          web.document.querySelector('script[src="$url"]')!
              as web.HTMLScriptElement;
      expect(script.async, isTrue);
      expect(script.parentElement, web.document.head);
    });

    test('that is refused says so, and can be asked again', () async {
      const url = 'http://127.0.0.1:9/refused.js';

      await expectLater(
        loadScript(url),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Refused: $url',
          ),
        ),
      );
      await expectLater(loadScript(url), throwsStateError);
      expect(scriptsOf(url), 2);
    });

    test('that never answers fails after fifteen seconds', () {
      fakeAsync((time) {
        Object? failure;
        unawaited(
          loadScript(counting('late')).catchError((Object error) {
            failure = error;
          }),
        );

        time.elapse(const Duration(seconds: 14, milliseconds: 999));
        expect(failure, isNull);
        time.elapse(const Duration(milliseconds: 1));
        expect(failure, isA<TimeoutException>());
      });
    });
  });

  group('the window of Apple', () {
    setUp(() {
      runInPage('''
        window.seen = {};
        window.AppleID = {auth: {
          init: function (config) { window.seen.config = config; },
          signIn: function () { return window.appleAnswer; }
        }};
      ''');
    });

    Future<String> ask() {
      return askAppleToken(
        clientId: 'fr.votidien.web',
        returnUrl: Uri.parse('https://votidien.test/retour'),
        nonce: 'n-1',
      );
    }

    test('asks for no scope, in a window, with the nonce', () async {
      runInPage(
        'window.appleAnswer = '
        "Promise.resolve({authorization: {id_token: 'jeton'}});",
      );

      expect(await ask(), 'jeton');
      expect(seenValue('config'), {
        'clientId': 'fr.votidien.web',
        'scope': '',
        'redirectURI': 'https://votidien.test/retour',
        'nonce': 'n-1',
        'usePopup': true,
      });
    });

    for (final code in ['popup_closed_by_user', 'user_cancelled_authorize']) {
      test('$code means the person gave up', () async {
        runInPage("window.appleAnswer = Promise.reject({error: '$code'});");

        await expectLater(ask(), throwsA(isA<AppleWindowClosed>()));
      });
    }

    test('another refusal says its code', () async {
      runInPage(
        "window.appleAnswer = Promise.reject({error: 'invalid_client'});",
      );

      await expectLater(
        ask(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Apple refused: invalid_client',
          ),
        ),
      );
    });

    test('a refusal without a code is unknown', () async {
      runInPage("window.appleAnswer = Promise.reject('boom');");

      await expectLater(
        ask(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Apple refused: unknown',
          ),
        ),
      );
    });
  });

  group('the frame', () {
    for (final canVote in [true, false]) {
      test('hears whether there is a vote to cast: $canVote', () async {
        final heard = Completer<web.MessageEvent>();
        final listener = ((web.MessageEvent event) {
          if (!heard.isCompleted) heard.complete(event);
        }).toJS;
        // The tests run in a frame of the page of the runner.
        final parent = web.window.parent!
          ..addEventListener('message', listener);
        addTearDown(() => parent.removeEventListener('message', listener));

        tellFrame(canVote: canVote);
        final event = await heard.future;

        // The message is copied into the page of the runner, whose objects
        // Dart does not convert: it is compared as JSON.
        final json = (parent as JSObject)
            .getProperty<JSObject>('JSON'.toJS)
            .callMethod<JSString>('stringify'.toJS, event.data);
        expect(json.toDart, '{"canVote":$canVote}');
        expect(event.origin, web.window.location.origin);
      });
    }
  });

  test('the cookie of the voting server goes with each request', () {
    expect(
      cookieClient(),
      isA<BrowserClient>().having(
        (client) => client.withCredentials,
        'withCredentials',
        isTrue,
      ),
    );
  });
}
