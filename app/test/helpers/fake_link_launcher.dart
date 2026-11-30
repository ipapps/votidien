import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// Stands for the browser of the phone.
class FakeLinkLauncher extends UrlLauncherPlatform
    with MockPlatformInterfaceMixin {
  String? opened;
  PreferredLaunchMode? mode;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened = url;
    mode = options.mode;
    return true;
  }
}
