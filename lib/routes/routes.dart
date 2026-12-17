import 'package:material_ui/material_ui.dart';
import 'package:torrents_digger/ui/screens/add_torrent_screen.dart';
import 'package:torrents_digger/ui/screens/additional_settings.dart';
import 'package:torrents_digger/ui/screens/bookmarks_screen.dart';
import 'package:torrents_digger/ui/screens/bookmarks_stats_screen.dart';
import 'package:torrents_digger/ui/screens/contribute_screen.dart';
import 'package:torrents_digger/ui/screens/custom_dns_screen.dart';
import 'package:torrents_digger/ui/screens/customs_screen.dart';
import 'package:torrents_digger/ui/screens/database_screen.dart';
import 'package:torrents_digger/ui/screens/default_trackers_screen.dart';
import 'package:torrents_digger/ui/screens/proxy_setting_screen.dart';
import 'package:torrents_digger/ui/screens/settings_screen.dart';
import 'package:torrents_digger/ui/screens/sources_settings_screen.dart';
import 'package:torrents_digger/ui/screens/js_extensions_screen.dart';
import 'package:torrents_digger/ui/screens/source_webview_screen.dart';
import 'package:torrents_digger/ui/screens/themes_screen.dart';
import '../ui/screens/main_screen.dart';
import 'routes_name.dart';

class Routes {
  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case RoutesName.mainScreen:
        return MaterialPageRoute(builder: (context) => const MainScreen());

      case RoutesName.settingsScreen:
        return MaterialPageRoute(builder: (context) => const SettingsScreen());

      case RoutesName.proxySettingScreen:
        return MaterialPageRoute(
          builder: (context) => const ProxySettingScreen(),
        );

      case RoutesName.bookmarksScreen:
        return MaterialPageRoute(builder: (context) => const BookmarksScreen());

      case RoutesName.databaseScreen:
        return MaterialPageRoute(builder: (context) => const DatabaseScreen());

      case RoutesName.defaultTrackersScreen:
        return MaterialPageRoute(
          builder: (context) => const DefaultTrackersScreen(),
        );

      case RoutesName.customsScreen:
        return MaterialPageRoute(builder: (context) => const CustomsScreen());

      case RoutesName.themesScreen:
        return MaterialPageRoute(builder: (context) => const ThemesScreen());

      case RoutesName.contributeScreen:
        return MaterialPageRoute(
          builder: (context) => const ContributeScreen(),
        );

      case RoutesName.additionalSettingsScreen:
        return MaterialPageRoute(
          builder: (context) => const AdditionalSettings(),
        );

      case RoutesName.sourcesSettingsScreen:
        return MaterialPageRoute(
          builder: (context) => const SourcesSettingsScreen(),
        );

      case RoutesName.jsExtensionsScreen:
        return MaterialPageRoute(
          builder: (context) => const JsExtensionsScreen(),
        );

      case RoutesName.customDNSScreen:
        return MaterialPageRoute(builder: (context) => const CustomDnsScreen());

      case RoutesName.bookmarkStatsScreen:
        return MaterialPageRoute(
          builder: (context) => const BookmarksStatsScreen(),
        );

      case RoutesName.addTorrentScreen:
        return MaterialPageRoute(
          builder: (context) => const AddTorrentScreen(),
        );

      case RoutesName.sourceWebViewScreen:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        return MaterialPageRoute(
          builder: (context) => SourceWebViewScreen(
            url: args['url'] as String? ?? '',
            title: args['title'] as String?,
          ),
        );

      default:
        return MaterialPageRoute(
          builder: (context) {
            return const Scaffold(
              body: Center(child: Text("No Route Found..")),
            );
          },
        );
    }
  }
}
