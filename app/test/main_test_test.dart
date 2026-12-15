import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/data/services/web_sign_in_service.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/main_test.dart' as local;
import 'package:votidien/ui/features/home/views/home_page.dart';
import 'package:votidien/ui/features/site/views/voting_site_page.dart';

void main() {
  test('the local account gives its name as a token', () async {
    const identity = local.LocalIdentity('7');

    expect(identity.provider, SignInProvider.google);
    expect(await identity.requestIdToken(), '7');
  });

  test('the local proof has the shape of an Android proof', () async {
    const proof = local.LocalDeviceProof();

    expect(await proof.prove('nonce'), {
      'platform': 'android',
      'token': 'local',
    });
  });

  test('the local sign-in only loads the check, and needs no window', () async {
    final loaded = <String>[];
    final service = local.localWebSignIn(
      '7',
      loadScript: (url) async => loaded.add(url),
    );

    expect(await service.prepare(), [SignInProvider.apple]);
    expect(loaded, [turnstileScript]);
    expect(await service.requestAppleToken('abc'), '7');
  });

  testWidgets('the local entry point starts the app', (tester) async {
    local.main();
    await tester.pump();

    expect(find.byType(HomePage), findsOneWidget);
  });

  testWidgets('on the web, the local entry point opens the voting page', (
    tester,
  ) async {
    await tester.pumpWidget(local.localEntry(web: true));
    await tester.pump();

    expect(find.byType(VotingSitePage), findsOneWidget);
  });
}
