import 'package:material_ui/material_ui.dart';
import 'package:torrents_digger/configs/extensions.dart';

class SearchBarWidget extends StatefulWidget {
  const SearchBarWidget({
    super.key,
    required this.searchController,
    required this.onSearchPressed,
  });

  final TextEditingController searchController;
  final VoidCallback onSearchPressed;

  @override
  State<SearchBarWidget> createState() => _SearchBarWidgetState();
}

class _SearchBarWidgetState extends State<SearchBarWidget> {
  final FocusNode _focusNode = FocusNode();
  bool _isFocused = false;
  bool _isSearchHovered = false;
  bool _isSearchPressed = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (_focusNode.hasFocus != _isFocused) {
      setState(() {
        _isFocused = _focusNode.hasFocus;
      });
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final accentColor = colors.aboutDialogIconColor;

    final double searchScale = _isSearchPressed
        ? 0.88
        : _isSearchHovered
        ? 1.12
        : 1.0;

    return AnimatedContainer(
      duration: duration,
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: colors.searchBarBackgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _isFocused
              ? accentColor.withValues(alpha: 0.72)
              : colors.generalTextColor.withValues(alpha: 0.18),
          width: _isFocused ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: _isFocused
                ? accentColor.withValues(alpha: 0.22)
                : Colors.transparent,
            blurRadius: _isFocused ? 12 : 0,
            spreadRadius: _isFocused ? 1 : 0,
          ),
        ],
      ),
      padding: const EdgeInsets.only(
        left: 16.0,
        right: 4.0,
        top: 2.0,
        bottom: 2.0,
      ),
      child: Row(
        children: [
          TweenAnimationBuilder<Color?>(
            duration: duration,
            curve: Curves.easeOutCubic,
            tween: ColorTween(
              begin: colors.generalTextColor,
              end: _isFocused ? accentColor : colors.generalTextColor,
            ),
            builder: (context, color, _) => Icon(
              Icons.arrow_forward_rounded,
              color: color,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              focusNode: _focusNode,
              controller: widget.searchController,
              style: TextStyle(color: colors.searchBarTextColor),
              onSubmitted: (_) {
                widget.onSearchPressed();
              },
              decoration: InputDecoration(
                hintText: 'Search Torrent',
                hintStyle: TextStyle(
                  color: colors.searchBarPlaceholderColor,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12.0),
              ),
            ),
          ),
          const SizedBox(width: 4),
          // Search Button with tactile hover/press micro-interaction
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _isSearchHovered = true),
            onExit: (_) => setState(() => _isSearchHovered = false),
            child: GestureDetector(
              onTapDown: (_) => setState(() => _isSearchPressed = true),
              onTapUp: (_) => setState(() => _isSearchPressed = false),
              onTapCancel: () => setState(() => _isSearchPressed = false),
              child: AnimatedScale(
                scale: searchScale,
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                child: IconButton(
                  onPressed: widget.onSearchPressed,
                  tooltip: 'Search',
                  icon: Icon(
                    Icons.search,
                    color: _isFocused || _isSearchHovered
                        ? accentColor
                        : colors.generalTextColor,
                    size: 26,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
