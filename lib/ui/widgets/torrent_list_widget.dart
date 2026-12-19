import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:torrents_digger/configs/extensions.dart';
import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/ui/widgets/expandable_torrent_card.dart';

class TorrentListWidget extends StatefulWidget {
  final List<Torrent> torrents;
  final bool showDensityToggle;

  const TorrentListWidget({
    super.key,
    required this.torrents,
    this.showDensityToggle = true,
  });

  @override
  State<TorrentListWidget> createState() => _TorrentListWidgetState();
}

class _TorrentListWidgetState extends State<TorrentListWidget> {
  static const int _maxStaggeredItems = 12;
  bool _allCardsView =
      false; // false = compact rows (expand on click), true = full cards
  int _listVersion = 0;

  @override
  void didUpdateWidget(covariant TorrentListWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.torrents, widget.torrents)) {
      _listVersion++;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.torrents.isEmpty) {
      return const SizedBox.shrink();
    }

    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showDensityToggle)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 2.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "${widget.torrents.length} ${widget.torrents.length == 1 ? 'Torrent' : 'Torrents'}",
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.appColors.cardSecondaryTextColor,
                  ),
                ),
                IconButton(
                  icon: AnimatedSwitcher(
                    duration: disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    transitionBuilder: (child, animation) {
                      return ScaleTransition(
                        scale: animation,
                        child: FadeTransition(opacity: animation, child: child),
                      );
                    },
                    child: Icon(
                      _allCardsView
                          ? Icons.view_headline_outlined
                          : Icons.view_agenda_outlined,
                      key: ValueKey(_allCardsView),
                      size: 22,
                      color: context.appColors.bookmarksDensityIconColor,
                    ),
                  ),
                  tooltip: _allCardsView ? "Contract" : "Expand",
                  onPressed: () {
                    setState(() {
                      _allCardsView = !_allCardsView;
                    });
                  },
                ),
              ],
            ),
          ),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: widget.torrents.length,
          itemBuilder: (context, index) {
            final torrent = widget.torrents[index];
            final card = ExpandableTorrentCard(
              key: ValueKey(torrent.infoHash),
              torrent: torrent,
              forceExpanded: _allCardsView,
            );

            if (disableAnimations || index >= _maxStaggeredItems) {
              return card;
            }

            return _StaggeredEntrance(
              key: ValueKey('stagger_${_listVersion}_${torrent.infoHash}_$index'),
              delay: Duration(milliseconds: index * 60),
              child: card,
            );
          },
        ),
      ],
    );
  }
}

class _StaggeredEntrance extends StatefulWidget {
  final Duration delay;
  final Widget child;

  const _StaggeredEntrance({
    super.key,
    required this.delay,
    required this.child,
  });

  @override
  State<_StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<_StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );

    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      _timer = Timer(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curved,
      child: widget.child,
      builder: (context, child) {
        final t = _curved.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1.0 - t) * 36.0),
            child: Transform.scale(
              scale: 0.94 + 0.06 * t,
              alignment: Alignment.topCenter,
              child: child,
            ),
          ),
        );
      },
    );
  }
}
