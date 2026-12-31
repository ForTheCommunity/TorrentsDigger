import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:torrents_digger/blocs/themes_bloc/themes_bloc.dart';
import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/sources/info_hash.dart';
import 'package:torrents_digger/themes/app_theme.dart';
import 'package:torrents_digger/themes/dark_theme.dart';

extension AppThemeExtension on BuildContext {
  AppTheme get appColors {
    try {
      return watch<ThemesBloc>().state.maybeWhen(
        themeState: (appColors, _, _) => appColors,
        orElse: () => DarkTheme(),
      );
    } catch (_) {
      return read<ThemesBloc>().state.maybeWhen(
        themeState: (appColors, _, _) => appColors,
        orElse: () => DarkTheme(),
      );
    }
  }

  AppTheme get readAppColors => read<ThemesBloc>().state.maybeWhen(
    themeState: (appColors, _, _) => appColors,
    orElse: () => DarkTheme(),
  );
}

extension TorrentClone on Torrent {
  Torrent withDate(String newDate) {
    return Torrent(
      infoHash: normalizeInfoHash(infoHash),
      name: name,
      magnet: magnet,
      size: size,
      date: newDate,
      seeders: seeders,
      leechers: leechers,
      totalDownloads: totalDownloads,
      sourceUrl: sourceUrl,
    );
  }
}
