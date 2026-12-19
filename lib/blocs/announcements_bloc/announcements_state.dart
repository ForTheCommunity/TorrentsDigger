part of 'announcements_bloc.dart';

@freezed
abstract class AnnouncementsState with _$AnnouncementsState {
  const AnnouncementsState._();

  const factory AnnouncementsState({
    @Default([]) List<Announcement> announcements,
    @Default([]) List<String> dismissedIds,
    DateTime? lastFetchedAt,
    @Default(true) bool enabled,
  }) = _AnnouncementsState;

  factory AnnouncementsState.fromJson(Map<String, dynamic> json) =>
      _$AnnouncementsStateFromJson(json);

  List<Announcement> visibleAnnouncements({
    AppVersionNumber? currentVersion,
    DateTime? now,
  }) {
    if (!enabled) return const [];
    final platform = getCurrentAnnouncementPlatform();
    return announcements
        .where(
          (a) =>
              !dismissedIds.contains(a.id) &&
              a.isEligible(
                appId: kAnnouncementAppId,
                platform: platform,
                currentVersion: currentVersion,
                now: now,
              ),
        )
        .toList();
  }
}
