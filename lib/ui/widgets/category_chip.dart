import 'package:material_ui/material_ui.dart';
import 'package:torrents_digger/configs/extensions.dart';

class CategoryChip extends StatefulWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget? trailing;

  const CategoryChip({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    required this.trailing,
  });

  @override
  State<CategoryChip> createState() => _CategoryChipState();
}

class _CategoryChipState extends State<CategoryChip> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final double scale = _isPressed
        ? 0.94
        : _isHovered
        ? 1.04
        : 1.0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: scale,
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 130),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(
              horizontal: 14.0,
              vertical: 8.0,
            ),
            decoration: BoxDecoration(
              color: colors.categoryChipBackgroundColor,
              border: Border.all(
                color: widget.isSelected || _isHovered
                    ? colors.categoryChipActiveBorderColor
                    : colors.categoryChipBorderColor,
                width: widget.isSelected ? 1.4 : 1.0,
              ),
              borderRadius: BorderRadius.circular(8.0),
              boxShadow: [
                BoxShadow(
                  color: widget.isSelected
                      ? colors.categoryChipActiveBorderColor.withValues(
                          alpha: 0.18,
                        )
                      : Colors.transparent,
                  blurRadius: widget.isSelected ? 8 : 0,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedDefaultTextStyle(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  style: TextStyle(
                    color: widget.isSelected
                        ? colors.categoryChipActiveTextColor
                        : colors.categoryChipTextColor,
                    fontWeight: widget.isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                  child: Text(widget.label),
                ),
                const SizedBox(width: 20),
                AnimatedSwitcher(
                  duration: duration,
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: animation,
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: widget.trailing != null
                      ? Padding(
                          key: const ValueKey('chip_trailing'),
                          padding: const EdgeInsets.only(left: 6),
                          child: widget.trailing!,
                        )
                      : const SizedBox.shrink(
                          key: ValueKey('chip_trailing_none'),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
