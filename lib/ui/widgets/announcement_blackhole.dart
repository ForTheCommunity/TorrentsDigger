import 'dart:math' as math;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:torrents_digger/blocs/announcements_bloc/announcements_bloc.dart';
import 'package:torrents_digger/configs/extensions.dart';
import 'package:torrents_digger/services/announcements_service.dart';
import 'package:torrents_digger/services/version_service.dart';
import 'package:torrents_digger/ui/widgets/launch_url.dart';

/// A small, curious blinking black-hole orb that appears only when there is an
/// active, undismissed announcement. Tapping it opens the announcement dialog.
class AnnouncementBlackHoleButton extends StatefulWidget {
  final double size;
  final EdgeInsetsGeometry padding;

  const AnnouncementBlackHoleButton({
    super.key,
    this.size = 44,
    this.padding = EdgeInsets.zero,
  });

  @override
  State<AnnouncementBlackHoleButton> createState() =>
      _AnnouncementBlackHoleButtonState();
}

class _AnnouncementBlackHoleButtonState
    extends State<AnnouncementBlackHoleButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  AppVersionNumber? _currentVersion;
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    )..repeat();
    _loadCurrentVersion();
  }

  Future<void> _loadCurrentVersion() async {
    try {
      final raw = await getAppCurrentVersion();
      final parsed = AppVersionNumber.tryParse(raw);
      if (mounted && parsed != null) {
        setState(() {
          _currentVersion = parsed;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations && _controller.isAnimating) {
      _controller.stop();
    } else if (!disableAnimations && !_controller.isAnimating) {
      _controller.repeat();
    }

    return BlocBuilder<AnnouncementsBloc, AnnouncementsState>(
      builder: (context, state) {
        final visible = state.visibleAnnouncements(
          currentVersion: _currentVersion,
        );

        final Widget child;
        if (visible.isEmpty) {
          child = const SizedBox.shrink(key: ValueKey('blackhole_hidden'));
        } else {
          final announcement = visible.first;
          final accentColor = announcement.type == 'warning'
              ? Colors.amber
              : context.appColors.aboutDialogIconColor;

          final targetScale = _isPressed
              ? 0.90
              : _isHovered
              ? 1.14
              : 1.0;

          child = Padding(
            key: ValueKey('blackhole_${announcement.id}'),
            padding: widget.padding,
            child: Tooltip(
              message: '???',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => setState(() => _isPressed = true),
                onTapUp: (_) => setState(() => _isPressed = false),
                onTapCancel: () => setState(() => _isPressed = false),
                onTap: () => showAnnouncementDialog(context, announcement),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) => setState(() => _isHovered = true),
                  onExit: (_) => setState(() => _isHovered = false),
                  child: AnimatedScale(
                    scale: targetScale,
                    duration: disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    child: SizedBox(
                      width: widget.size,
                      height: widget.size,
                      child: AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) {
                          return CustomPaint(
                            painter: _BlackHolePainter(
                              progress: _controller.value,
                              accentColor: accentColor,
                              isHovered: _isHovered,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return AnimatedSwitcher(
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 280),
          reverseDuration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutBack,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (widgetChild, animation) {
            return FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.25, end: 1.0).animate(animation),
                child: widgetChild,
              ),
            );
          },
          child: child,
        );
      },
    );
  }
}

class _BlackHolePainter extends CustomPainter {
  final double progress;
  final Color accentColor;
  final bool isHovered;

  _BlackHolePainter({
    required this.progress,
    required this.accentColor,
    required this.isHovered,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final angle = progress * 2 * math.pi;

    // Smooth breathing + subtle cosmic blink flare
    final breath = 0.5 + 0.5 * math.sin(angle * 2);
    final flare = math.pow(0.5 + 0.5 * math.sin(angle * 3 - 0.8), 6).toDouble();
    final hoverBoost = isHovered ? 0.22 : 0.0;
    final pulse = (0.48 + 0.36 * breath + 0.24 * flare + hoverBoost).clamp(
      0.0,
      1.0,
    );
    final breathScale = 0.94 + 0.06 * breath;

    // Derive hot plasma & deep outer edge colors from the theme accent
    final hsl = HSLColor.fromColor(accentColor);
    final hotPlasma = Color.lerp(accentColor, Colors.white, 0.72)!;
    final outerEdge = hsl
        .withHue((hsl.hue + 28) % 360)
        .withLightness((hsl.lightness * 0.78).clamp(0.15, 0.65))
        .toColor();

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(breathScale);

    final w = size.width;
    final coreRadius = w * 0.205;
    final haloRadius = w * 0.52;
    const tilt = -0.34;

    // 1. Deep outer gravitational glow
    final outerHaloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          accentColor.withValues(alpha: 0.42 * pulse),
          outerEdge.withValues(alpha: 0.22 * pulse),
          Colors.transparent,
        ],
        stops: const [0.22, 0.58, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: haloRadius));
    canvas.drawCircle(Offset.zero, haloRadius, outerHaloPaint);

    // 2. Gravitational lensing (Einstein ring arcs bent over & under the core)
    canvas.save();
    canvas.rotate(tilt);
    final lensTopRect = Rect.fromCenter(
      center: Offset(0, -coreRadius * 0.22),
      width: coreRadius * 2.55,
      height: coreRadius * 2.25,
    );
    final lensGlowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2)
      ..shader = SweepGradient(
        transform: GradientRotation(-angle * 0.6),
        colors: [
          Colors.transparent,
          accentColor.withValues(alpha: 0.75 * pulse),
          hotPlasma.withValues(alpha: 0.85 * pulse),
          accentColor.withValues(alpha: 0.45 * pulse),
          Colors.transparent,
        ],
      ).createShader(lensTopRect);
    canvas.drawArc(lensTopRect, math.pi * 1.08, math.pi * 0.84, false, lensGlowPaint);

    final lensBottomRect = Rect.fromCenter(
      center: Offset(0, coreRadius * 0.20),
      width: coreRadius * 2.35,
      height: coreRadius * 2.05,
    );
    final lensBottomPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8)
      ..color = accentColor.withValues(alpha: 0.45 * pulse);
    canvas.drawArc(lensBottomRect, math.pi * 0.14, math.pi * 0.72, false, lensBottomPaint);

    // 3. Back half of the tilted accretion disk (soft bloom + crisp plasma band)
    final diskRect = Rect.fromCenter(
      center: Offset.zero,
      width: w * 0.86,
      height: w * 0.29,
    );
    final diskBackGlow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.6
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6)
      ..shader = SweepGradient(
        transform: GradientRotation(angle),
        colors: [
          outerEdge.withValues(alpha: 0.15 * pulse),
          accentColor.withValues(alpha: 0.85 * pulse),
          hotPlasma.withValues(alpha: 0.90 * pulse),
          outerEdge.withValues(alpha: 0.25 * pulse),
          outerEdge.withValues(alpha: 0.15 * pulse),
        ],
      ).createShader(diskRect);
    canvas.drawArc(diskRect, math.pi, math.pi, false, diskBackGlow);

    final diskBackCore = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..shader = SweepGradient(
        transform: GradientRotation(angle),
        colors: [
          accentColor.withValues(alpha: 0.25 * pulse),
          hotPlasma.withValues(alpha: 0.95 * pulse),
          Colors.white.withValues(alpha: 0.90 * pulse),
          accentColor.withValues(alpha: 0.30 * pulse),
          accentColor.withValues(alpha: 0.25 * pulse),
        ],
      ).createShader(diskRect);
    canvas.drawArc(diskRect, math.pi, math.pi, false, diskBackCore);
    canvas.restore();

    // 4. Razor-sharp photon ring around the event horizon (with flare)
    final photonGlow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = accentColor.withValues(alpha: 0.45 + 0.45 * pulse)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2);
    canvas.drawCircle(Offset.zero, coreRadius + 0.9, photonGlow);

    final photonEdge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = Colors.white.withValues(alpha: 0.45 + 0.55 * pulse);
    canvas.drawCircle(Offset.zero, coreRadius + 0.4, photonEdge);

    // 5. Pitch-black event horizon singularity (with subtle inner depth)
    final corePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.black,
          Colors.black,
          const Color(0xFF06060A),
        ],
        stops: const [0.0, 0.78, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: coreRadius));
    canvas.drawCircle(Offset.zero, coreRadius, corePaint);

    // 6. Front half of accretion disk crossing in front of the black hole
    //    with Doppler beaming (brighter on the approaching side)
    canvas.save();
    canvas.rotate(tilt);
    final diskFrontGlow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.4
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4)
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          hotPlasma.withValues(alpha: 0.95 * pulse),
          accentColor.withValues(alpha: 0.90 * pulse),
          outerEdge.withValues(alpha: 0.45 * pulse),
        ],
      ).createShader(diskRect);
    canvas.drawArc(diskRect, 0.04, math.pi - 0.08, false, diskFrontGlow);

    final diskFrontCore = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.white.withValues(alpha: 0.98 * pulse),
          hotPlasma.withValues(alpha: 0.92 * pulse),
          accentColor.withValues(alpha: 0.55 * pulse),
        ],
      ).createShader(diskRect);
    canvas.drawArc(diskRect, 0.06, math.pi - 0.12, false, diskFrontCore);

    // 7. Orbiting stardust particles being pulled in
    for (int i = 0; i < 4; i++) {
      final speed = i.isEven ? 1.0 : 2.0;
      final pAngle = angle * speed + i * (math.pi / 2);
      final rx = w * (0.34 + (i % 2) * 0.08);
      final ry = w * (0.13 + (i % 2) * 0.04);
      final px = math.cos(pAngle) * rx;
      final py = math.sin(pAngle) * ry;
      final twinkle = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(pAngle * 2 + i));
      final particlePaint = Paint()
        ..color = (i == 0 ? Colors.white : hotPlasma).withValues(
          alpha: (twinkle * pulse).clamp(0.0, 1.0),
        );
      canvas.drawCircle(Offset(px, py), i == 0 ? 1.45 : 1.05, particlePaint);
    }
    canvas.restore();

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BlackHolePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.isHovered != isHovered;
  }
}

Future<void> showAnnouncementDialog(
  BuildContext context,
  Announcement announcement,
) {
  final disableAnimations = MediaQuery.disableAnimationsOf(context);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.58),
    transitionDuration: disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 260),
    pageBuilder: (dialogContext, _, _) {
      return _AnnouncementDialog(announcement: announcement);
    },
    transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
      if (disableAnimations) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      );
      final fade = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOut,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: fade,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(fade),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.84, end: 1.0).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

class _AnnouncementDialog extends StatefulWidget {
  final Announcement announcement;

  const _AnnouncementDialog({required this.announcement});

  @override
  State<_AnnouncementDialog> createState() => _AnnouncementDialogState();
}

class _AnnouncementDialogState extends State<_AnnouncementDialog> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'promo':
        return Icons.rocket_launch_rounded;
      case 'warning':
        return Icons.warning_amber_rounded;
      default:
        return Icons.campaign_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final announcement = widget.announcement;
    final colors = context.appColors;
    final accentColor = announcement.type == 'warning'
        ? Colors.amber
        : colors.aboutDialogIconColor;
    final isDetailed =
        announcement.highlights.isNotEmpty ||
        announcement.body.contains('\n') ||
        announcement.body.length > 110;
    final maxScrollHeight = math.min(
      340.0,
      MediaQuery.of(context).size.height * 0.45,
    );

    return AlertDialog(
      backgroundColor: colors.aboutDialogBackgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: accentColor.withValues(alpha: 0.4),
          width: 1,
        ),
      ),
      contentPadding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
      actionsPadding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
      content: SizedBox(
        width: 450,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(
                  color: accentColor.withValues(alpha: 0.35),
                  width: 1.5,
                ),
              ),
              child: Icon(
                _iconForType(announcement.type),
                size: 26,
                color: accentColor,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              announcement.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.cardPrimaryTextColor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (announcement.tags.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: announcement.tags.map((tag) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            if (announcement.body.isNotEmpty ||
                announcement.highlights.isNotEmpty) ...[
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxScrollHeight),
                child: Scrollbar(
                  controller: _scrollController,
                  thumbVisibility: isDetailed,
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    padding: EdgeInsets.only(right: isDetailed ? 8 : 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: isDetailed
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: [
                        if (announcement.body.isNotEmpty)
                          Text(
                            announcement.body,
                            textAlign: isDetailed
                                ? TextAlign.start
                                : TextAlign.center,
                            style: TextStyle(
                              color: colors.cardSecondaryTextColor,
                              fontSize: 13.5,
                              height: 1.45,
                            ),
                          ),
                        if (announcement.highlights.isNotEmpty) ...[
                          if (announcement.body.isNotEmpty)
                            const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: colors.cardColor,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: colors.cardSecondaryTextColor
                                    .withValues(alpha: 0.15),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: announcement.highlights.map((point) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        margin: const EdgeInsets.only(
                                          top: 6,
                                          right: 8,
                                        ),
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          color: accentColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          point,
                                          style: TextStyle(
                                            color: colors.cardPrimaryTextColor,
                                            fontSize: 12.5,
                                            height: 1.38,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () {
                context.read<AnnouncementsBloc>().add(
                  AnnouncementsEvent.dismiss(announcement.id),
                );
                Navigator.pop(context);
              },
              style: TextButton.styleFrom(
                foregroundColor: colors.cardSecondaryTextColor,
              ),
              child: const Text('Dismiss'),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  style: TextButton.styleFrom(
                    foregroundColor: colors.cardSecondaryTextColor,
                  ),
                  child: const Text('Later'),
                ),
                if (announcement.hasSafeUrl) ...[
                  const SizedBox(width: 6),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.proxySaveButtonBackgroundColor,
                      foregroundColor: colors.proxySaveButtonTextColor,
                      side: BorderSide(
                        color: colors.proxySaveButtonBorderColor,
                        width: 1,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    label: Text(
                      announcement.ctaLabel ?? 'Learn More',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      openUrl(
                        urlType: UrlType.normalLink,
                        url: announcement.url!,
                        title: announcement.title,
                        context: context,
                        forceExternal: announcement.openExternally,
                      );
                    },
                  ),
                ],
              ],
            ),
          ],
        ),
      ],
    );
  }
}
