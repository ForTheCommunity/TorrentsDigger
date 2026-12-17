import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:torrents_digger/blocs/sources_bloc/get_source_details_data.dart';
import 'package:torrents_digger/configs/nsfw_helper.dart';
import 'package:torrents_digger/models/models.dart';

part 'source_bloc.freezed.dart';
part 'source_bloc.g.dart';
part 'source_events.dart';
part 'source_state.dart';

class SourceBloc extends HydratedBloc<SourceWidgetEvents, SourceState> {
  SourceBloc() : super(SourceState(sources: [])) {
    on<LoadSources>(_onLoadSources);
    on<SelectSource>(_onSelectSource);
    on<SelectCategory>(_onSelectCategory);
    on<SelectFilter>(_onSelectFilter);
    on<SelectSorting>(_onSelectSorting);
    on<SelectSortingOrder>(_onSelectSortingOrder);
    on<ToggleRememberSelections>(_onToggleRememberSelections);
    on<ToggleHideNsfw>(_onToggleHideNsfw);
    on<ToggleSource>(_onToggleSource);
    on<EnableAllSources>(_onEnableAllSources);
    on<EnableDefaultSources>(_onEnableDefaultSources);
    on<DisableAllSources>(_onDisableAllSources);
  }

  Future<void> _onLoadSources(
    LoadSources event,
    Emitter<SourceState> emit,
  ) async {
    final data = await initialSourceDetailsData();
    if (data.isEmpty) {
      emit(
        state.copyWith(
          sources: const [],
          hasLoaded: true,
          selectedSource: null,
          selectedCategory: null,
          selectedFilter: null,
          selectedSorting: null,
          selectedSortingOrder: null,
        ),
      );
      return;
    }

    final availableNames = data.map((s) => s.sourceName).toSet();
    final currentSelected = state.selectedSource;
    final bool needsSelection =
        currentSelected == null ||
        !availableNames.contains(currentSelected) ||
        !state.isSourceEnabled(currentSelected);

    if (needsSelection) {
      final enabledSource = data
          .where((s) => state.isSourceEnabled(s.sourceName))
          .firstOrNull;
      final nextSource = enabledSource?.sourceName;
      final saved = (state.rememberSelections && nextSource != null)
          ? state.savedSelectedSourceData[nextSource]
          : null;
      emit(
        state.copyWith(
          sources: data,
          hasLoaded: true,
          selectedSource: nextSource,
          selectedCategory: saved?.selectedCategory,
          selectedFilter: saved?.selectedFilter,
          selectedSorting: saved?.selectedSorting,
          selectedSortingOrder: saved?.selectedSortingOrder,
        ),
      );
      return;
    }

    emit(state.copyWith(sources: data, hasLoaded: true));
  }

  void _onToggleRememberSelections(
    ToggleRememberSelections event,
    Emitter<SourceState> emit,
  ) {
    emit(
      _updateSavedSourceData(
        state.copyWith(rememberSelections: event.isEnabled),
      ),
    );
  }

  void _onToggleHideNsfw(
    ToggleHideNsfw event,
    Emitter<SourceState> emit,
  ) {
    emit(state.copyWith(hideNsfw: event.isEnabled));
  }

  void _onToggleSource(
    ToggleSource event,
    Emitter<SourceState> emit,
  ) {
    List<String> updated;
    if (state.disabledSources.isEmpty) {
      final allNames = state.sources.map((s) => s.sourceName).toList();
      updated = allNames
          .where((s) => !SourcesConfig.isDefaultEnabled(s))
          .toList();
    } else if (state.disabledSources.contains('__ALL_ENABLED__')) {
      updated = [];
    } else {
      updated = List<String>.from(state.disabledSources);
    }

    if (event.isEnabled) {
      updated.remove(event.sourceName);
      if (updated.isEmpty) {
        updated.add('__ALL_ENABLED__');
      }
    } else {
      updated.remove('__ALL_ENABLED__');
      if (!updated.contains(event.sourceName)) {
        updated.add(event.sourceName);
      }
    }
    emit(state.copyWith(disabledSources: updated));
  }

  void _onEnableAllSources(
    EnableAllSources event,
    Emitter<SourceState> emit,
  ) {
    emit(state.copyWith(disabledSources: ['__ALL_ENABLED__']));
  }

  void _onEnableDefaultSources(
    EnableDefaultSources event,
    Emitter<SourceState> emit,
  ) {
    emit(state.copyWith(disabledSources: []));
  }

  void _onDisableAllSources(
    DisableAllSources event,
    Emitter<SourceState> emit,
  ) {
    emit(state.copyWith(disabledSources: List<String>.from(event.allSources)));
  }

  void _onSelectSource(SelectSource event, Emitter<SourceState> emit) {
    // Checking if this newly selected source is in savedSelectedSourceData Map.
    SourceStateHydration? savedSelectedSourceData;
    // check if rememberSelections is enabled
    if (state.rememberSelections) {
      savedSelectedSourceData =
          state.savedSelectedSourceData[event.selectedSource];
    }
    emit(
      state.copyWith(
        selectedSource: event.selectedSource,
        // Hydrating Saved Source Data or resetting to null if none exist
        selectedCategory: savedSelectedSourceData?.selectedCategory,
        selectedFilter: savedSelectedSourceData?.selectedFilter,
        selectedSorting: savedSelectedSourceData?.selectedSorting,
        selectedSortingOrder: savedSelectedSourceData?.selectedSortingOrder,
      ),
    );
  }

  void _onSelectCategory(SelectCategory event, Emitter<SourceState> emit) {
    emit(
      _updateSavedSourceData(state.copyWith(selectedCategory: event.category)),
    );
  }

  void _onSelectFilter(SelectFilter event, Emitter<SourceState> emit) {
    emit(_updateSavedSourceData(state.copyWith(selectedFilter: event.filter)));
  }

  void _onSelectSorting(SelectSorting event, Emitter<SourceState> emit) {
    emit(
      _updateSavedSourceData(state.copyWith(selectedSorting: event.sorting)),
    );
  }

  void _onSelectSortingOrder(
    SelectSortingOrder event,
    Emitter<SourceState> emit,
  ) {
    emit(
      _updateSavedSourceData(
        state.copyWith(selectedSortingOrder: event.sortingOder),
      ),
    );
  }

  SourceState _updateSavedSourceData(SourceState state) {
    // if no source is selected or hydration is disabled, we can't save any data.
    if (state.selectedSource == null || !state.rememberSelections) return state;

    // getting existing data for this source
    // or create a new blank one if it is new;
    final currentSavedSourceData =
        state.savedSelectedSourceData[state.selectedSource!] ??
        const SourceStateHydration();

    // new config object that combines the old config with the
    // currently selected values in the state.
    final newSourceData = currentSavedSourceData.copyWith(
      selectedCategory: state.selectedCategory,
      selectedFilter: state.selectedFilter,
      selectedSorting: state.selectedSorting,
      selectedSortingOrder: state.selectedSortingOrder,
    );

    // a copy of the main map so we can modify it.
    final newSavedSourceData = Map<String, SourceStateHydration>.from(
      state.savedSelectedSourceData,
    );

    // updating
    newSavedSourceData[state.selectedSource!] = newSourceData;

    // Returning the state with the updated map.
    // Because the state changed, HydratedBloc will automatically save this to Hive Database/Box.
    return state.copyWith(savedSelectedSourceData: newSavedSourceData);
  }

  @override
  SourceState? fromJson(Map<String, dynamic> json) {
    final state = SourceState.fromJson(json);
    // if Remember Selection is disabled then
    // resetting all values to null.
    if (!state.rememberSelections) {
      return state.copyWith(
        selectedSource: null,
        selectedCategory: null,
        selectedFilter: null,
        selectedSorting: null,
        selectedSortingOrder: null,
      );
    }
    return state;
  }

  @override
  Map<String, dynamic>? toJson(SourceState state) => state.toJson();
}
