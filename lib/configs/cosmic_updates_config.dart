import 'dart:io';
import 'package:ftc_updates/ftc_updates.dart';
import 'package:material_ui/material_ui.dart';
import 'package:torrents_digger/configs/extensions.dart';
import 'package:torrents_digger/network/http_client.dart';
import 'package:torrents_digger/ui/widgets/circular_progress_bar_widget.dart';
import 'package:torrents_digger/ui/widgets/launch_url.dart';
import 'package:torrents_digger/ui/widgets/scaffold_messenger.dart';

const String kAppFallbackVersion = 'v1.3.1+31';

const String _kGitLabTagsApiUrl =
    'https://gitlab.com/api/v4/projects/73090806/repository/tags';
const String _kGitHubTagsApiUrl =
    'https://api.github.com/repos/ForTheCommunity/TorrentsDigger/tags';
const String _kGitLabReleasesUrl =
    'https://gitlab.com/ForTheCommunity/torrentsdigger/-/releases';
const String _kGitLabChangelogUrl =
    'https://gitlab.com/ForTheCommunity/torrentsdigger/-/raw/main/CHANGELOG.md?ref_type=heads';
const String _kGitHubChangelogUrl =
    'https://raw.githubusercontent.com/ForTheCommunity/TorrentsDigger/refs/heads/main/CHANGELOG.md';
const String _kFlathubUrl =
    'https://flathub.org/apps/io.gitlab.ForTheCommunity.torrentsdigger';
const String _kFDroidUrl =
    'https://f-droid.org/packages/org.forthecommunity.torrentsdigger';

final CosmicConfig torrentsDiggerCosmicConfig = CosmicConfig(
  appId: 'torrents_digger',
  httpGet: (url) async {
    final response = await sendHttpRequest(
      url,
      throwOnCloudflare: false,
    ).timeout(const Duration(seconds: 8));
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.body;
    }
    throw HttpException('HTTP status ${response.statusCode}');
  },
  onOpenUrl: (context, url, {title, forceExternal = true}) {
    return openUrl(
      urlType: UrlType.normalLink,
      url: url,
      title: title,
      context: context,
      forceExternal: forceExternal,
    );
  },
  onShowMessage: (_, message) {
    createSnackBar(message: message, duration: 2);
  },
  loadingBuilder: (_) => const SizedBox(
    width: 22,
    height: 22,
    child: CircularProgressBarWidget(),
  ),
  updateConfig: AppUpdateConfig(
    appName: 'Torrents Digger',
    fallbackVersion: kAppFallbackVersion,
    tagsUrls: const [_kGitLabTagsApiUrl, _kGitHubTagsApiUrl],
    changelogUrls: const [_kGitLabChangelogUrl, _kGitHubChangelogUrl],
    fallbackChangelogText:
        'A new release of Torrents Digger is available with updated sources, performance improvements, and bug fixes.',
    bannerHelpTextBuilder: (_) {
      if (Platform.isAndroid) {
        return 'Update via F-Droid or download the latest APK from GitLab.';
      }
      if (Platform.isLinux) {
        return 'Update via Flathub, AppMan, or download AppImage/.flatpak/.tar from GitLab.';
      }
      if (Platform.isWindows) {
        return 'Download the latest .exe installer from GitLab releases.';
      }
      return 'Tap here to see update instructions for your platform.';
    },
    whereToUpdateHeaderBuilder: (_) {
      if (Platform.isAndroid) {
        return 'Update via F-Droid or direct APK download:';
      }
      if (Platform.isLinux) {
        return 'Update from Flathub or GitLab releases:';
      }
      if (Platform.isWindows) {
        return 'Download latest .exe from GitLab releases:';
      }
      return 'Choose your installation source below to update:';
    },
    sourcesBuilder: (detectedSource) {
      if (Platform.isAndroid) {
        return const [
          UpdateSourceItem(
            icon: Icons.android_rounded,
            title: 'F-Droid',
            isDetected: true,
            description:
                'Torrents Digger is distributed on Android via F-Droid. Update directly within the F-Droid client app.\n\nNote: Upstream release tags usually take 1–3 days to be built and signed by F-Droid servers.',
            linkActionText: 'Open F-Droid Package',
            linkUrl: _kFDroidUrl,
          ),
          UpdateSourceItem(
            icon: Icons.install_mobile_rounded,
            title: 'Direct APK (GitLab Releases)',
            isDetected: false,
            description:
                'Download the latest standalone .apk file directly from the GitLab releases page for immediate installation without waiting for store sync.',
            linkActionText: 'Download APK from GitLab',
            linkUrl: _kGitLabReleasesUrl,
          ),
        ];
      }
      if (Platform.isLinux) {
        return [
          UpdateSourceItem(
            icon: Icons.inventory_2_outlined,
            title: 'Flathub (Flatpak)',
            isDetected: detectedSource == InstallSourceGuess.flatpak,
            description:
                'If you installed Torrents Digger from Flathub, update it using your desktop Software Center or run this terminal command:',
            command: 'flatpak update io.gitlab.ForTheCommunity.torrentsdigger',
            linkActionText: 'Open Flathub Page',
            linkUrl: _kFlathubUrl,
          ),
          const UpdateSourceItem(
            icon: Icons.terminal_rounded,
            title: 'AppMan / AM (Linux Package Manager)',
            isDetected: false,
            description:
                'If you installed Torrents Digger using AppMan or AM, run this command to update:',
            command: 'appman update torrents_digger',
          ),
          UpdateSourceItem(
            icon: Icons.cloud_download_outlined,
            title: 'GitLab Releases (AppImage / .flatpak / .tar)',
            isDetected: detectedSource == InstallSourceGuess.appImage,
            description:
                'Download standalone AppImage, offline .flatpak file, or Linux bundle (.tar) directly from the GitLab releases page.',
            linkActionText: 'Download from GitLab Releases',
            linkUrl: _kGitLabReleasesUrl,
          ),
        ];
      }
      if (Platform.isWindows) {
        return const [
          UpdateSourceItem(
            icon: Icons.window_rounded,
            title: 'GitLab Releases (.exe)',
            isDetected: true,
            description:
                'Download the latest .exe installer / executable directly from the GitLab releases page.',
            linkActionText: 'Download .exe from GitLab',
            linkUrl: _kGitLabReleasesUrl,
          ),
        ];
      }
      return const [
        UpdateSourceItem(
          icon: Icons.cloud_download_outlined,
          title: 'GitLab Releases',
          isDetected: true,
          description:
              'Download the latest release package directly from official GitLab releases.',
          linkActionText: 'Open GitLab Releases',
          linkUrl: _kGitLabReleasesUrl,
        ),
      ];
    },
  ),
);

CosmicTheme cosmicThemeFromAppColors(BuildContext context) {
  final colors = context.appColors;
  return CosmicTheme(
    dialogBackgroundColor: colors.aboutDialogBackgroundColor,
    cardColor: colors.cardColor,
    accentColor: colors.aboutDialogIconColor,
    warningColor: Colors.amber,
    primaryTextColor: colors.cardPrimaryTextColor,
    secondaryTextColor: colors.cardSecondaryTextColor,
    borderColor: colors.bookmarksStatsBorderColor,
    ctaBackgroundColor: colors.proxySaveButtonBackgroundColor,
    ctaForegroundColor: colors.proxySaveButtonTextColor,
    ctaBorderColor: colors.proxySaveButtonBorderColor,
  );
}

class TorrentsDiggerCosmicOrb extends StatelessWidget {
  final double size;

  const TorrentsDiggerCosmicOrb({super.key, this.size = 46});

  @override
  Widget build(BuildContext context) {
    return CosmicOrbButton(
      size: size,
      theme: cosmicThemeFromAppColors(context),
    );
  }
}
