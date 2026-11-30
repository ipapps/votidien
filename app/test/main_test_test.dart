import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/main_test.dart' as local;
import 'package:votidien/ui/features/home/views/home_page.dart';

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

  testWidgets('the local entry point starts the app', (tester) async {
    local.main();
    await tester.pump();

    expect(find.byType(HomePage), findsOneWidget);
  });
}
