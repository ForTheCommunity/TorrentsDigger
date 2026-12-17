import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/sources/customs.dart';
import 'package:torrents_digger/ui/widgets/scaffold_messenger.dart';

part 'customs_torrents_event.dart';
part 'customs_torrents_state.dart';
part 'customs_torrents_bloc.freezed.dart';

class CustomsTorrentsBloc
    extends Bloc<CustomsTorrentsEvent, CustomsTorrentsState> {
  int? _lastSourceIndex;
  int? _lastListingIndex;

  CustomsTorrentsBloc() : super(_Initial()) {
    on<_SearchTorrents>(_loadCustomTorrents);
    on<_Reset>(_resetTorrents);
  }

  void retryLast() {
    final sourceIdx = _lastSourceIndex;
    final listingIdx = _lastListingIndex;
    if (sourceIdx != null && listingIdx != null) {
      add(
        CustomsTorrentsEvent.searchCustomTorrents(
          selectedSourceIndex: sourceIdx,
          selectedListingIndex: listingIdx,
        ),
      );
    }
  }

  Future<void> _loadCustomTorrents(
    _SearchTorrents event,
    Emitter<CustomsTorrentsState> emit,
  ) async {
    _lastSourceIndex = event.selectedSourceIndex;
    _lastListingIndex = event.selectedListingIndex;
    try {
      emit(CustomsTorrentsState.loading());

      final (torrents, _) = await digCustomTorrents(
        selectedSourceIndex: BigInt.from(event.selectedSourceIndex),
        selectedListingIndex: BigInt.from(event.selectedListingIndex),
      );
      emit(CustomsTorrentsState.loaded(torrents: torrents));
    } catch (e) {
      final errorStr = e.toString();
      emit(CustomsTorrentsState.error(errorMessage: errorStr));
      if (!errorStr.contains('CLOUDFLARE_CHALLENGE:')) {
        createSnackBar(
          message: "Error searching torrents: $errorStr",
          duration: 5,
        );
      }
    }
  }

  void _resetTorrents(_Reset event, Emitter<CustomsTorrentsState> emit) {
    emit(const CustomsTorrentsState.initial());
  }
}
