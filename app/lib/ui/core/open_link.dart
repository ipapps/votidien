import 'package:url_launcher/url_launcher.dart';

/// Opens a page in the browser of the phone. It runs outside the app, so that
/// no web view keeps anything about the person.
Future<void> openLink(Uri url) async {
  await launchUrl(url, mode: LaunchMode.externalApplication);
}
