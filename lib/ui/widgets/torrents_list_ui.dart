import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:torrents_digger/blocs/torrent_bloc/torrent_bloc.dart';
import 'package:torrents_digger/configs/extensions.dart';
import 'package:torrents_digger/ui/widgets/cf_solver_dialog.dart';
import 'package:torrents_digger/ui/widgets/circular_progress_bar_widget.dart';
import 'package:torrents_digger/ui/widgets/pagination_widget.dart';
import 'package:torrents_digger/ui/widgets/torrent_list_widget.dart';

class TorrentsListUi extends StatelessWidget {
  const TorrentsListUi({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<TorrentBloc, TorrentState>(
      listener: (context, state) {
        if (state is TorrentCloudflareChallengeState && state.autoPrompt) {
          final torrentBloc = context.read<TorrentBloc>();
          CloudflareSolverDialog.show(context, state.challengeUrl).then((
            solved,
          ) {
            if (!context.mounted) return;
            if (solved == true) {
              torrentBloc.add(state.retryEvent);
            }
          });
        }
      },
      builder: (context, state) {
        final disableAnimations = MediaQuery.disableAnimationsOf(context);
        final Widget content;

        switch (state) {
          case TorrentInitial():
            content = Center(
              key: const ValueKey('torrent_initial'),
              child: Text(
                "Search Torrent , Get Torrents...",
                style: TextStyle(
                  color: context.appColors.generalTextColor,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            );
          case TorrentSearchLoading():
            content = const Center(
              key: ValueKey('torrent_loading'),
              child: CircularProgressBarWidget(),
            );
          case TorrentSearchSuccess():
            content = state.torrents.isEmpty
                ? Center(
                    key: const ValueKey('torrent_empty'),
                    child: Text(
                      "No Torrent Found...",
                      style: TextStyle(
                        color: context.appColors.generalTextColor,
                      ),
                    ),
                  )
                : Column(
                    key: ValueKey(
                      'torrent_results_${state.torrents.first.infoHash}_${state.torrents.length}',
                    ),
                    children: [
                      TorrentListWidget(torrents: state.torrents),
                      PaginationWidget(),
                    ],
                  );
          case TorrentCloudflareChallengeState():
            content = Center(
              key: ValueKey('torrent_cf_${state.challengeUrl}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.security_outlined,
                      size: 48,
                      color: context.appColors.circularProgressIndicatorColor,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      state.autoPrompt
                          ? "Cloudflare verification required"
                          : "Verification failed or expired. Please solve again.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: context.appColors.generalTextColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            context.appColors.circularProgressIndicatorColor,
                        foregroundColor: context.appColors.scaffoldColor,
                      ),
                      icon: const Icon(Icons.open_in_browser),
                      label: const Text("Solve Verification Challenge"),
                      onPressed: () {
                        final torrentBloc = context.read<TorrentBloc>();
                        CloudflareSolverDialog.show(
                          context,
                          state.challengeUrl,
                        ).then((solved) {
                          if (!context.mounted) return;
                          if (solved == true) {
                            torrentBloc.add(state.retryEvent);
                          }
                        });
                      },
                    ),
                  ],
                ),
              ),
            );

          case TorrentSearchFailure():
            content = Center(
              key: const ValueKey('torrent_error'),
              child: Text(
                "Failed to fetch Torrents \n Error : ${state.error}",
                style: TextStyle(
                  color: context.appColors.generalTextColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            );
        }

        return AnimatedSwitcher(
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 240),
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
                scale: Tween<double>(begin: 0.98, end: 1.0).animate(animation),
                alignment: Alignment.topCenter,
                child: child,
              ),
            );
          },
          child: content,
        );
      },
    );
  }
}
