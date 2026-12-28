import 'dart:async';
import 'dart:io';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ftc_updates/ftc_updates.dart';
import 'package:torrents_digger/configs/cosmic_updates_config.dart';
import 'package:torrents_digger/blocs/bookmark_blocs/bookmark_bloc/bookmark_bloc.dart';
import 'package:torrents_digger/blocs/bookmark_blocs/bookmarks_stats_bloc/bookmarks_stats_bloc.dart';
import 'package:torrents_digger/blocs/bookmark_blocs/category_bloc/category_bloc.dart';
import 'package:torrents_digger/blocs/bookmark_blocs/tags_bloc/tags_bloc.dart';
import 'package:torrents_digger/blocs/customs_blocs/customs_dropdown_bloc/customs_bloc.dart';
import 'package:torrents_digger/blocs/customs_blocs/customs_torrents/customs_torrents_bloc.dart';
import 'package:torrents_digger/blocs/default_trackers_bloc/default_trackers_bloc.dart';
import 'package:torrents_digger/blocs/pagination_bloc/pagination_bloc.dart';
import 'package:torrents_digger/blocs/sources_bloc/source_bloc.dart';
import 'package:torrents_digger/blocs/themes_bloc/themes_bloc.dart';
import 'package:torrents_digger/blocs/torrent_bloc/torrent_bloc.dart';
import 'package:torrents_digger/configs/extensions.dart';
import 'package:torrents_digger/configs/hydration.dart';
import 'package:torrents_digger/configs/webview_config.dart';
import 'package:torrents_digger/ui/widgets/launch_url.dart';
import 'package:torrents_digger/ui/widgets/scaffold_messenger.dart';
import 'package:torrents_digger/database/initialize.dart';
import 'package:torrents_digger/routes/routes.dart';
import 'package:torrents_digger/routes/routes_name.dart';

Future<void> main() async {
  // Ensuring Flutter is Initialized
  WidgetsFlutterBinding.ensureInitialized();
  // Initializing Database
  await initializeDatabase();

  // configuring custom WebKit / WebView2 environment
  // directories on Linux & Windows platform.
  await webviewConfig();

  // Hydration Setup
  await hydrationSetup();

  // loading Active Default TRACKERS_STRING in the background
  unawaited(loadTrackersString());

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => SourceBloc()..add(LoadSources())),
        BlocProvider(create: (_) => PaginationBloc()),
        BlocProvider(
          create: (context) =>
              TorrentBloc(paginationBloc: context.read<PaginationBloc>()),
        ),
        BlocProvider(create: (_) => BookmarkBloc()),
        BlocProvider(
          create: (_) =>
              BookmarkedIhBloc()..add(BookmarkedIhEvent.loadInfoHashes()),
        ),
        BlocProvider(
          create: (_) =>
              DefaultTrackersBloc()
                ..add(DefaultTrackersEvent.loadTrackersList()),
        ),
        BlocProvider(
          create: (_) => CustomsBloc()..add(CustomsEvent.loadCustoms()),
        ),
        BlocProvider(create: (_) => CustomsTorrentsBloc()),
        BlocProvider(
          lazy: false,
          create: (_) => ThemesBloc()..add(ThemesEvent.loadTheme()),
        ),
        BlocProvider(create: (_) => CategoryBloc()),
        BlocProvider(create: (_) => BookmarksStatsBloc()),
        BlocProvider(create: (_) => TagsBloc()),
        BlocProvider(
          create: (_) =>
              CommunityUpdatesBloc(config: torrentsDiggerCosmicConfig),
        ),
        BlocProvider(
          create: (_) => AppUpdateCubit(config: torrentsDiggerCosmicConfig),
        ),
      ],
      child: BlocBuilder<ThemesBloc, ThemesState>(
        builder: (context, state) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            navigatorKey: navigatorKey,
            scaffoldMessengerKey:
                scaffoldMessengerKey, // Assigning the global key
            title: "Torrents Digger",
            themeAnimationDuration: const Duration(milliseconds: 320),
            themeAnimationCurve: Curves.easeOutCubic,
            theme: ThemeData(
              pageTransitionsTheme: PageTransitionsTheme(
                builders: <TargetPlatform, PageTransitionsBuilder>{
                  TargetPlatform.android: const ZoomPageTransitionsBuilder(),
                  TargetPlatform.iOS: const CupertinoPageTransitionsBuilder(),
                  TargetPlatform.linux: const ZoomPageTransitionsBuilder(),
                  TargetPlatform.windows: const ZoomPageTransitionsBuilder(),
                  TargetPlatform.macOS: const CupertinoPageTransitionsBuilder(),
                },
              ),
              brightness: Brightness.dark,
              scaffoldBackgroundColor: context.appColors.scaffoldColor,
              appBarTheme: AppBarTheme(
                backgroundColor: context.appColors.appBarBackgroundColor,
                titleTextStyle: TextStyle(
                  color: context.appColors.appBarTextColor,
                  fontSize: 25,
                ),
                systemOverlayStyle: SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness:
                      context.appColors.statusBarIconBrightness,
                  statusBarBrightness: context.appColors.statusBarBrightness,
                ),
              ),
              scrollbarTheme: ScrollbarThemeData(
                thumbColor: WidgetStateProperty.all(
                  context.appColors.scrollbarColor,
                ),
                thickness: WidgetStateProperty.all(
                  Platform.isAndroid || Platform.isIOS
                      ? 10.0
                      : Platform.isWindows ||
                            Platform.isLinux ||
                            Platform.isMacOS
                      ? 8.0
                      : 9.0,
                ),

                interactive: true,
              ),
            ),
            initialRoute: RoutesName.mainScreen,
            onGenerateRoute: Routes.generateRoute,
          );
        },
      ),
    );
  }
}
