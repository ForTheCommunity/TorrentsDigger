part of 'announcements_bloc.dart';

@freezed
class AnnouncementsEvent with _$AnnouncementsEvent {
  const factory AnnouncementsEvent.fetchIfStale({
    @Default(false) bool force,
  }) = _FetchIfStale;

  const factory AnnouncementsEvent.dismiss(String id) = _Dismiss;

  const factory AnnouncementsEvent.setEnabled(bool enabled) = _SetEnabled;
}
