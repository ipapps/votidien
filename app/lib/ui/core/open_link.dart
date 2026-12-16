import 'package:url_launcher/url_launcher.dart';

/// Opens a page in the browser of the phone. It runs outside the app, so that
/// no web view keeps anything about the person. A phone without a browser
/// that can open it simply stays where it is.
Future<void> openLink(Uri url) async {
  try {
    await launchUrl(url, mode: LaunchMode.externalApplication);
  } on Exception {
    return;
  }
}
