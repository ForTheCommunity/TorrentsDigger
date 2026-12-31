import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:torrents_digger/blocs/bookmark_blocs/bookmark_bloc/bookmark_bloc.dart';
import 'package:torrents_digger/configs/extensions.dart';
import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/sources/info_hash.dart';
import 'package:torrents_digger/ui/widgets/torrent_card.dart';

class ExpandableTorrentCard extends StatefulWidget {
  final Torrent torrent;
  final bool forceExpanded;

  const ExpandableTorrentCard({
    super.key,
    required this.torrent,
    this.forceExpanded = false,
  });

  @override
  State<ExpandableTorrentCard> createState() => _ExpandableTorrentCardState();
}

class _ExpandableTorrentCardState extends State<ExpandableTorrentCard> {
  static const double _dockClearance = 96.0;
  bool _isManuallyExpanded = false;
  bool _isCompactHovered = false;

  void _expand() {
    setState(() => _isManuallyExpanded = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      final scrollable = Scrollable.maybeOf(context);
      if (box == null || scrollable == null || !box.hasSize) return;
      final scrollBox = scrollable.context.findRenderObject() as RenderBox?;
      if (scrollBox == null || !scrollBox.hasSize) return;

      final cardBottom = box.localToGlobal(Offset(0, box.size.height)).dy;
      final visibleBottom =
          scrollBox.localToGlobal(Offset(0, scrollBox.size.height)).dy -
          _dockClearance;

      if (cardBottom > visibleBottom) {
        final pos = scrollable.position;
        final target = (pos.pixels + (cardBottom - visibleBottom)).clamp(
          pos.minScrollExtent,
          pos.maxScrollExtent,
        );
        if (target > pos.pixels) {
          pos.animateTo(
            target,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isExpanded = widget.forceExpanded || _isManuallyExpanded;
    final colors = context.appColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    final Widget activeChild = isExpanded
        ? _buildExpandedView()
        : _buildCompactRow(colors, disableAnimations);

    return AnimatedSize(
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 220),
        reverseDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 160),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) {
          return Stack(
            alignment: Alignment.topCenter,
            children: [
              ...previousChildren,
              ?currentChild,
            ],
          );
        },
        transitionBuilder: (child, animation) {
          if (disableAnimations) return child;
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.97, end: 1.0).animate(animation),
              alignment: Alignment.topCenter,
              child: child,
            ),
          );
        },
        child: activeChild,
      ),
    );
  }

  Widget _buildExpandedView() {
    final normalizedHash = normalizeInfoHash(widget.torrent.infoHash);
    final cardWidget = Padding(
      key: ValueKey('expanded_$normalizedHash'),
      padding: const EdgeInsets.symmetric(horizontal: 4.0),
      child: TorrentCard(torrent: widget.torrent),
    );

    if (widget.forceExpanded) {
      return cardWidget;
    }

    // Tap on card area collapses back to row
    return GestureDetector(
      key: ValueKey('expanded_tap_$normalizedHash'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() {
          _isManuallyExpanded = false;
        });
      },
      child: cardWidget,
    );
  }

  Widget _buildCompactRow(dynamic colors, bool disableAnimations) {
    final normalizedHash = normalizeInfoHash(widget.torrent.infoHash);
    final accentColor = colors.aboutDialogIconColor;
    final hoverDuration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 160);

    // Clean, modern Compact Row View: clicks expand into full card
    return MouseRegion(
      key: ValueKey('compact_$normalizedHash'),
      onEnter: (_) => setState(() => _isCompactHovered = true),
      onExit: (_) => setState(() => _isCompactHovered = false),
      child: AnimatedContainer(
        duration: hoverDuration,
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(vertical: 3.5, horizontal: 4.0),
        decoration: BoxDecoration(
          color: colors.cardColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _isCompactHovered
                ? accentColor.withValues(alpha: 0.45)
                : colors.cardSecondaryTextColor.withValues(alpha: 0.14),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: _isCompactHovered
                  ? accentColor.withValues(alpha: 0.10)
                  : Colors.transparent,
              blurRadius: _isCompactHovered ? 10 : 0,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _expand,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 12.0,
                vertical: 10.0,
              ),
              child: Row(
                children: [
                  BlocBuilder<BookmarkedIhBloc, BookmarkedIhState>(
                    builder: (context, state) {
                      final bool isBookmarked = state.maybeWhen(
                        loaded: (infoHashes) =>
                            infoHashes.contains(normalizedHash),
                        orElse: () => false,
                      );

                      return AnimatedContainer(
                        duration: hoverDuration,
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: isBookmarked
                              ? colors.bookmarkedIconColor.withValues(
                                  alpha: 0.16,
                                )
                              : colors.cardSecondaryTextColor.withValues(
                                  alpha: 0.08,
                                ),
                          borderRadius: BorderRadius.circular(10),
                          border: isBookmarked
                              ? Border.all(
                                  color: colors.bookmarkedIconColor.withValues(
                                    alpha: 0.35,
                                  ),
                                  width: 1,
                                )
                              : null,
                        ),
                        child: AnimatedSwitcher(
                          duration: disableAnimations
                              ? Duration.zero
                              : const Duration(milliseconds: 240),
                          switchInCurve: Curves.easeOutBack,
                          transitionBuilder: (child, animation) =>
                              ScaleTransition(
                                scale: Tween<double>(
                                  begin: 0.5,
                                  end: 1.0,
                                ).animate(animation),
                                child: FadeTransition(
                                  opacity: animation,
                                  child: child,
                                ),
                              ),
                          child: Icon(
                            isBookmarked
                                ? Icons.folder_zip
                                : Icons.folder_zip_outlined,
                            key: ValueKey(isBookmarked),
                            size: 20,
                            color: isBookmarked
                                ? colors.bookmarkedIconColor
                                : colors.bookmarksSidebarSelectedTileTextColor,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.torrent.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.cardPrimaryTextColor,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.1,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Text(
                              widget.torrent.size,
                              style: TextStyle(
                                color: colors.cardSecondaryTextColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Container(
                              width: 3,
                              height: 3,
                              margin: const EdgeInsets.symmetric(horizontal: 5),
                              decoration: BoxDecoration(
                                color: colors.cardSecondaryTextColor.withValues(
                                  alpha: 0.4,
                                ),
                                shape: BoxShape.circle,
                              ),
                            ),
                            Icon(
                              Icons.arrow_upward_rounded,
                              size: 13,
                              color: Colors.greenAccent[400],
                            ),
                            const SizedBox(width: 2),
                            Text(
                              widget.torrent.seeders,
                              style: TextStyle(
                                color: Colors.greenAccent[400],
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.arrow_downward_rounded,
                              size: 13,
                              color: Colors.redAccent[200],
                            ),
                            const SizedBox(width: 2),
                            Text(
                              widget.torrent.leechers,
                              style: TextStyle(
                                color: Colors.redAccent[200],
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (widget.torrent.date.isNotEmpty) ...[
                              Container(
                                width: 3,
                                height: 3,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.cardSecondaryTextColor
                                      .withValues(alpha: 0.4),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              Icon(
                                Icons.calendar_today_rounded,
                                size: 11,
                                color: colors.cardSecondaryTextColor.withValues(
                                  alpha: 0.8,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  widget.torrent.date,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: colors.cardSecondaryTextColor,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedContainer(
                    duration: hoverDuration,
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: _isCompactHovered
                          ? accentColor.withValues(alpha: 0.14)
                          : colors.cardSecondaryTextColor.withValues(
                              alpha: 0.06,
                            ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.unfold_more_rounded,
                      size: 18,
                      color: _isCompactHovered
                          ? accentColor
                          : colors.cardSecondaryTextColor.withValues(
                              alpha: 0.7,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
