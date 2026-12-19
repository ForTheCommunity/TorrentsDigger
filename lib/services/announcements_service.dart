import 'dart:convert';
import 'dart:io';
import 'package:torrents_digger/network/http_client.dart';
import 'package:torrents_digger/services/version_service.dart';

const String kAnnouncementAppId = 'torrents_digger';
const String kGitLabAnnouncementsUrl =
    'https://gitlab.com/ForTheCommunity/announcements/-/raw/main/announcements.json';
const String kGitHubAnnouncementsUrl =
    'https://raw.githubusercontent.com/ForTheCommunity/announcements/main/announcements.json';

String getCurrentAnnouncementPlatform() {
  if (Platform.isAndroid) return 'android';
  if (Platform.isLinux) return 'linux';
  if (Platform.isWindows) return 'windows';
  if (Platform.isMacOS) return 'macos';
  if (Platform.isIOS) return 'ios';
  return 'unknown';
}

class Announcement {
  final String id;
  final bool enabled;
  final List<String> apps;
  final List<String> platforms;
  final String type;
  final String title;
  final String body;
  final List<String> tags;
  final List<String> highlights;
  final String? ctaLabel;
  final String? url;
  final bool openExternally;
  final String? minAppVersion;
  final String? maxAppVersion;
  final DateTime? startsAt;
  final DateTime? expiresAt;

  const Announcement({
    required this.id,
    required this.enabled,
    required this.apps,
    required this.platforms,
    required this.type,
    required this.title,
    required this.body,
    this.tags = const [],
    this.highlights = const [],
    this.ctaLabel,
    this.url,
    this.openExternally = true,
    this.minAppVersion,
    this.maxAppVersion,
    this.startsAt,
    this.expiresAt,
  });

  factory Announcement.fromJson(Map<String, dynamic> json) {
    List<String> parseStringList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
    }

    DateTime? parseDate(dynamic raw) {
      if (raw is! String || raw.trim().isEmpty) return null;
      return DateTime.tryParse(raw.trim())?.toUtc();
    }

    String? parseOptionalString(dynamic raw) {
      if (raw is! String) return null;
      final trimmed = raw.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    return Announcement(
      id: (json['id']?.toString() ?? '').trim(),
      enabled: json['enabled'] == true,
      apps: parseStringList(json['apps']),
      platforms: parseStringList(json['platforms']),
      type: (json['type']?.toString() ?? 'info').trim().toLowerCase(),
      title: (json['title']?.toString() ?? '').trim(),
      body: (json['body']?.toString() ?? '').trim(),
      tags: parseStringList(json['tags']),
      highlights: parseStringList(json['highlights']),
      ctaLabel: parseOptionalString(json['ctaLabel']),
      url: parseOptionalString(json['url']),
      openExternally: json['openExternally'] is bool
          ? json['openExternally'] as bool
          : true,
      minAppVersion: parseOptionalString(json['minAppVersion']),
      maxAppVersion: parseOptionalString(json['maxAppVersion']),
      startsAt: parseDate(json['startsAt']),
      expiresAt: parseDate(json['expiresAt']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'enabled': enabled,
      'apps': apps,
      'platforms': platforms,
      'type': type,
      'title': title,
      'body': body,
      'tags': tags,
      'highlights': highlights,
      'ctaLabel': ctaLabel,
      'url': url,
      'openExternally': openExternally,
      'minAppVersion': minAppVersion,
      'maxAppVersion': maxAppVersion,
      'startsAt': startsAt?.toUtc().toIso8601String(),
      'expiresAt': expiresAt?.toUtc().toIso8601String(),
    };
  }

  bool get hasSafeUrl {
    if (url == null) return false;
    final uri = Uri.tryParse(url!);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  bool isEligible({
    required String appId,
    required String platform,
    AppVersionNumber? currentVersion,
    DateTime? now,
  }) {
    if (!enabled || id.isEmpty || title.isEmpty) return false;

    final matchesApp = apps.contains('*') || apps.contains(appId);
    if (!matchesApp) return false;

    final matchesPlatform =
        platforms.isEmpty ||
        platforms.contains('*') ||
        platforms.contains(platform);
    if (!matchesPlatform) return false;

    final utcNow = (now ?? DateTime.now()).toUtc();
    if (startsAt != null && utcNow.isBefore(startsAt!)) return false;
    if (expiresAt != null && !utcNow.isBefore(expiresAt!)) return false;

    if (currentVersion != null) {
      if (minAppVersion != null) {
        final minVer = AppVersionNumber.tryParse(minAppVersion!);
        if (minVer != null && currentVersion.compareTo(minVer) < 0) {
          return false;
        }
      }
      if (maxAppVersion != null) {
        final maxVer = AppVersionNumber.tryParse(maxAppVersion!);
        if (maxVer != null && currentVersion.compareTo(maxVer) > 0) {
          return false;
        }
      }
    }

    return true;
  }
}

Future<List<Announcement>> fetchAnnouncementsFeed() async {
  String responseBody;
  try {
    responseBody = await _fetchString(kGitLabAnnouncementsUrl);
  } catch (_) {
    responseBody = await _fetchString(kGitHubAnnouncementsUrl);
  }

  final dynamic decoded = jsonDecode(responseBody);
  final List<dynamic> rawList;
  if (decoded is Map<String, dynamic> && decoded['announcements'] is List) {
    rawList = decoded['announcements'] as List<dynamic>;
  } else if (decoded is List) {
    rawList = decoded;
  } else {
    throw const FormatException('Invalid announcements JSON format');
  }

  return rawList
      .whereType<Map>()
      .map((item) => Announcement.fromJson(Map<String, dynamic>.from(item)))
      .where((a) => a.id.isNotEmpty)
      .toList();
}

Future<String> _fetchString(String url) async {
  final response = await sendHttpRequest(
    url,
    throwOnCloudflare: false,
  ).timeout(const Duration(seconds: 8));
  if (response.statusCode >= 200 && response.statusCode < 300) {
    return response.body;
  }
  throw HttpException('HTTP status ${response.statusCode}');
}
