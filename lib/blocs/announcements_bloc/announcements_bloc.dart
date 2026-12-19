import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:torrents_digger/services/announcements_service.dart';
import 'package:torrents_digger/services/version_service.dart';

part 'announcements_bloc.freezed.dart';
part 'announcements_bloc.g.dart';
part 'announcements_event.dart';
part 'announcements_state.dart';

class AnnouncementsBloc
    extends HydratedBloc<AnnouncementsEvent, AnnouncementsState> {
  static const Duration _cacheTtl = Duration(hours: 12);
  bool _isFetching = false;

  AnnouncementsBloc() : super(const AnnouncementsState()) {
    on<_FetchIfStale>(_onFetchIfStale);
    on<_Dismiss>(_onDismiss);
    on<_SetEnabled>(_onSetEnabled);
  }

  Future<void> _onFetchIfStale(
    _FetchIfStale event,
    Emitter<AnnouncementsState> emit,
  ) async {
    if (_isFetching) return;
    if (!state.enabled && !event.force) return;

    if (!event.force && state.lastFetchedAt != null) {
      final elapsed = DateTime.now().toUtc().difference(state.lastFetchedAt!);
      if (elapsed < _cacheTtl) return;
    }

    _isFetching = true;
    try {
      final fetched = await fetchAnnouncementsFeed();
      emit(
        state.copyWith(
          announcements: fetched,
          lastFetchedAt: DateTime.now().toUtc(),
        ),
      );
    } catch (_) {
      // Fail silently when offline or upstream is unreachable
    } finally {
      _isFetching = false;
    }
  }

  void _onDismiss(
    _Dismiss event,
    Emitter<AnnouncementsState> emit,
  ) {
    if (event.id.isEmpty || state.dismissedIds.contains(event.id)) return;
    emit(state.copyWith(dismissedIds: [...state.dismissedIds, event.id]));
  }

  void _onSetEnabled(
    _SetEnabled event,
    Emitter<AnnouncementsState> emit,
  ) {
    emit(state.copyWith(enabled: event.enabled));
    if (event.enabled) {
      add(const AnnouncementsEvent.fetchIfStale());
    }
  }

  @override
  AnnouncementsState? fromJson(Map<String, dynamic> json) {
    try {
      return AnnouncementsState.fromJson(json);
    } catch (_) {
      return const AnnouncementsState();
    }
  }

  @override
  Map<String, dynamic>? toJson(AnnouncementsState state) {
    return state.toJson();
  }
}
