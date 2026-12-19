import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:torrents_digger/blocs/pagination_bloc/pagination_bloc.dart';
import 'package:torrents_digger/blocs/sources_bloc/source_bloc.dart';
import 'package:torrents_digger/blocs/torrent_bloc/torrent_bloc.dart';
import 'package:torrents_digger/configs/extensions.dart';
import 'package:torrents_digger/ui/widgets/circular_progress_bar_widget.dart';
import 'package:torrents_digger/ui/widgets/scaffold_messenger.dart';

class PaginationWidget extends StatelessWidget {
  const PaginationWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final sourceState = context.watch<SourceBloc>().state;

    // if source doesn't have pagination option
    if (!(sourceState.selectedDetails?.queryOptions.pagination ?? false)) {
      return const SizedBox.shrink();
    }

    final isTorrentLoading =
        context.watch<TorrentBloc>().state is TorrentSearchLoading;

    return BlocBuilder<PaginationBloc, PaginationState>(
      builder: (context, state) {
        return state.maybeWhen(
          initial: () => const SizedBox.shrink(),
          loading: () => const CircularProgressBarWidget(),
          error: (error) {
            createSnackBar(message: "Pagination Error: $error", duration: 5);
            return Text("Pagination Error : $error");
          },
          loaded: (pagination) {
            final currentPage = pagination.currentPage;
            final previousPage = pagination.previousPage;
            final nextPage = pagination.nextPage;

            if (currentPage == null &&
                previousPage == null &&
                nextPage == null) {
              return const SizedBox.shrink();
            }

            final hasPrevious = previousPage != null && !isTorrentLoading;
            final hasNext = nextPage != null && !isTorrentLoading;
            final disableAnimations = MediaQuery.disableAnimationsOf(context);

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _PaginationArrowButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    enabled: hasPrevious,
                    activeColor: context
                        .appColors
                        .paginationPreviousButtonBackgroundColor,
                    onPressed: hasPrevious
                        ? () => _onPageChange(context, previousPage)
                        : null,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          "Page ",
                          style: TextStyle(
                            fontSize: 14,
                            color: context.appColors.cardSecondaryTextColor,
                          ),
                        ),
                        AnimatedSwitcher(
                          duration: disableAnimations
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) {
                            if (disableAnimations) return child;
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.35),
                                  end: Offset.zero,
                                ).animate(animation),
                                child: child,
                              ),
                            );
                          },
                          child: Text(
                            "$currentPage",
                            key: ValueKey(currentPage),
                            style: TextStyle(
                              color:
                                  context.appColors.paginationCurrentTextColor,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _PaginationArrowButton(
                    icon: Icons.arrow_forward_ios_rounded,
                    enabled: hasNext,
                    activeColor: context
                        .appColors
                        .paginationNextButtonBackgroundColor,
                    onPressed: hasNext
                        ? () => _onPageChange(context, nextPage)
                        : null,
                  ),
                ],
              ),
            );
          },
          orElse: () => const SizedBox.shrink(),
        );
      },
    );
  }

  void _onPageChange(BuildContext context, int page) {
    final torrentState = context.read<TorrentBloc>().state;
    if (torrentState is TorrentSearchLoading) return;

    final sourceState = context.read<SourceBloc>().state;

    if (torrentState is TorrentSearchSuccess) {
      final String torrentName = torrentState.torrentName;
      final details = sourceState.selectedDetails;

      if (sourceState.selectedSource != null && details != null) {
        context.read<TorrentBloc>().add(
          SearchTorrents(
            torrentName: torrentName,
            sourceIndex: getIndex(
              sourceState.sources.map((e) => e.sourceName).toList(),
              sourceState.selectedSource,
            ),
            categoryIndex: getIndex(
              details.categories,
              sourceState.selectedCategory,
            ),
            filterIndex: getIndex(
              details.sourceFilters,
              sourceState.selectedFilter,
            ),
            sortingIndex: getIndex(
              details.sourceSortings,
              sourceState.selectedSorting,
            ),
            sortingOrderIndex: getIndex(
              details.sourceSortingOrders,
              sourceState.selectedSortingOrder,
            ),
            page: page,
          ),
        );
      }
    } else {
      createSnackBar(message: "Search Not Active...", duration: 2);
    }
  }
}

// Helper function to get index
int getIndex(List<String> list, String? selected) =>
    (list.isNotEmpty && selected != null) ? list.indexOf(selected) : -1;


class _PaginationArrowButton extends StatefulWidget {
  final IconData icon;
  final bool enabled;
  final Color activeColor;
  final VoidCallback? onPressed;

  const _PaginationArrowButton({
    required this.icon,
    required this.enabled,
    required this.activeColor,
    required this.onPressed,
  });

  @override
  State<_PaginationArrowButton> createState() => _PaginationArrowButtonState();
}

class _PaginationArrowButtonState extends State<_PaginationArrowButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final double scale = !widget.enabled
        ? 1.0
        : _isPressed
        ? 0.86
        : _isHovered
        ? 1.16
        : 1.0;

    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTapDown: widget.enabled
            ? (_) => setState(() => _isPressed = true)
            : null,
        onTapUp: widget.enabled
            ? (_) => setState(() => _isPressed = false)
            : null,
        onTapCancel: widget.enabled
            ? () => setState(() => _isPressed = false)
            : null,
        child: AnimatedScale(
          scale: scale,
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 130),
          curve: Curves.easeOutCubic,
          child: IconButton(
            onPressed: widget.onPressed,
            splashRadius: 20,
            icon: Icon(
              widget.icon,
              size: 18,
              color: widget.enabled
                  ? widget.activeColor
                  : context.appColors.cardSecondaryTextColor.withValues(
                      alpha: 0.2,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
