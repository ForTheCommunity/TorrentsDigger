import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:torrents_digger/blocs/themes_bloc/themes_bloc.dart';
import 'package:torrents_digger/configs/extensions.dart';
import 'package:torrents_digger/themes/themes.dart';
import 'package:torrents_digger/ui/widgets/circular_progress_bar_widget.dart';

class ThemesScreen extends StatelessWidget {
  const ThemesScreen({super.key});

  String _getThemeDescription(String themeCode) {
    switch (themeCode) {
      case darkThemeCode:
        return "Modern slate dark theme";
      case matrixThemeCode:
        return "Classic terminal hacker green";
      case amoledThemeCode:
        return "Pure pitch black for OLED displays";
      default:
        return "Custom application theme";
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      appBar: AppBar(
        title: Text('Themes', style: TextStyle(color: colors.appBarTextColor)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: BlocBuilder<ThemesBloc, ThemesState>(
        builder: (context, state) {
          return state.when(
            initial: () {
              context.read<ThemesBloc>().add(const ThemesEvent.loadTheme());
              return const Center(child: CircularProgressBarWidget());
            },
            loading: () => const Center(child: CircularProgressBarWidget()),
            themeState:
                (currentAppTheme, currentAppThemeName, currentAppThemeCode) {
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                        itemCount: availableThemes.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final theme = availableThemes[index];
                          final bool isSelected =
                              currentAppThemeCode == theme.themeCode;

                          final disableAnimations =
                              MediaQuery.disableAnimationsOf(context);

                          return AnimatedContainer(
                            duration: disableAnimations
                                ? Duration.zero
                                : const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                            decoration: BoxDecoration(
                              color: colors.contributeCardBackgroundColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? colors.activeThemeIconColor
                                    : Colors.transparent,
                                width: isSelected ? 1.8 : 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: isSelected
                                      ? colors.activeThemeIconColor.withValues(
                                          alpha: 0.16,
                                        )
                                      : colors.contributeCardShadowColor
                                            .withValues(alpha: 0.12),
                                  blurRadius: isSelected ? 12 : 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                              onTap: () {
                                if (!isSelected) {
                                  context.read<ThemesBloc>().add(
                                    ThemesEvent.changeTheme(appTheme: theme),
                                  );
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    // Theme color palette preview swatch
                                    Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: theme.scaffoldColor,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Colors.grey.withValues(
                                            alpha: 0.35,
                                          ),
                                          width: 1,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          _colorDot(theme.cardColor),
                                          const SizedBox(width: 3),
                                          _colorDot(theme.settingsIconsColor),
                                          const SizedBox(width: 3),
                                          _colorDot(theme.seedersIconColor),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 14),

                                    // Theme Title & Description
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            theme.themeName,
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              color: colors.settingsTextColor,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _getThemeDescription(
                                              theme.themeCode,
                                            ),
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: colors.settingsTextColor
                                                  .withValues(alpha: 0.7),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                    // Active checkmark indicator
                                    AnimatedSwitcher(
                                      duration: disableAnimations
                                          ? Duration.zero
                                          : const Duration(milliseconds: 220),
                                      switchInCurve: Curves.easeOutBack,
                                      transitionBuilder: (child, animation) {
                                        if (disableAnimations) return child;
                                        return ScaleTransition(
                                          scale: Tween<double>(
                                            begin: 0.5,
                                            end: 1.0,
                                          ).animate(animation),
                                          child: FadeTransition(
                                            opacity: animation,
                                            child: child,
                                          ),
                                        );
                                      },
                                      child: isSelected
                                          ? Icon(
                                              Icons.check_circle_rounded,
                                              key: const ValueKey('selected'),
                                              color:
                                                  colors.activeThemeIconColor,
                                              size: 24,
                                            )
                                          : Icon(
                                              Icons
                                                  .radio_button_unchecked_rounded,
                                              key: const ValueKey('unselected'),
                                              color: colors.settingsIconsColor
                                                  .withValues(alpha: 0.35),
                                              size: 22,
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
          );
        },
      ),
    );
  }

  Widget _colorDot(Color color) {
    return Container(
      width: 12,
      height: 28,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}
