/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../ruh/ruh_models.dart';
import '../app_tiles.dart';
import '../cards/continue_card.dart';
import '../cards/history_card.dart';
import '../cards/ruh_card.dart';
import '../home_controller.dart';
import '../remote_focus_controller.dart';
import '../tv_design.dart';
import '../widgets/compact_shelf.dart';
import '../widgets/fully_visible_shelf.dart';
import 'launch_callback.dart';

/// For You: Continue Watching, the week's trending titles on this TV's
/// services, the app rail and Finished or moved on.
class ForYouPage extends StatelessWidget {
  const ForYouPage({
    super.key,
    required this.controller,
    required this.focus,
    required this.metrics,
    required this.onLaunch,
    required this.onContinueActions,
    required this.onHistoryActions,
    required this.onRuhTitle,
  });

  /// Where the page starts, in design pixels: high enough that the app rail
  /// shows whole under Continue Watching's cards at rest.
  static const contentTop = 494.0;

  static const continueRow = 'for-you-continue';
  static const trendingRow = 'for-you-trending';
  static const appsRow = 'for-you-apps';
  static const historyRow = 'for-you-history';

  final HomeController controller;
  final RemoteFocusController focus;
  final TvMetrics metrics;
  final LaunchCallback onLaunch;
  final ValueChanged<ContinueWatchingItem> onContinueActions;
  final ValueChanged<CompletedItem> onHistoryActions;

  /// Select on a trending card: the title panel, with its row.
  final void Function(CatalogTitle title, CatalogShelf shelf) onRuhTitle;

  /// The rows the page shows for [controller]'s data, top to bottom.
  static List<FocusRowSpec> rows(HomeController controller) => [
        if (controller.continueWatching.isNotEmpty)
          FocusRowSpec(
            continueRow,
            controller.continueWatching.map((item) => item.id).toList(),
          ),
        if (controller.trendingRows.services case final trending?)
          FocusRowSpec(
            trendingRow,
            trending.items.map((item) => item.entryId).toList(),
          ),
        if (controller.apps.isNotEmpty)
          FocusRowSpec(
            appsRow,
            controller.apps.map((app) => app.id).toList(),
          ),
        if (controller.history.isNotEmpty)
          FocusRowSpec(
            historyRow,
            controller.history.map((item) => item.id).toList(),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    // New's card (16:9, TvCard) with 24 between cards; the Continue card
    // adds its two caption lines underneath (11 + 26.4 + 21.6). The row is
    // no taller than that: at rest the whole app rail must still fit below
    // it, which is why the page starts at contentTop.
    final cardWidth = metrics.px(TvCard.width);
    final mediaHeight = metrics.px(TvCard.height);
    final cardExtent = metrics.px(TvCard.width + TvCard.gap);
    final continueHeight = metrics.px(TvCard.height + 59);
    // The circles are about the old tiles' height, so the whole
    // row still shows at rest under Continue Watching; the names appear
    // below the row while it has focus, in room left under it.
    final appDiameter = metrics.px(120);
    final appWidth = metrics.px(148);
    final appHeight = appDiameter;
    // The cards whose title is on Ruh carry the Ruh dot, and their row says
    // what it means once.
    final continueOnRuh = {
      for (final item in controller.continueWatching)
        if (controller.ruhTitleFor(item.title, item.contentType) != null)
          item.id,
    };
    final historyOnRuh = {
      for (final item in controller.history)
        if (controller.ruhTitleFor(item.title, item.contentType) != null)
          item.id,
    };
    return FocusTraversalGroup(
      key: const Key('for-you-content'),
      policy: ReadingOrderTraversalPolicy(),
      child: SingleChildScrollView(
        key: const PageStorageKey('for-you-scroll'),
        controller: focus.pageScrollController(HomeDestination.forYou),
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.only(
          top: metrics.focusPadding,
          bottom: metrics.px(330),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FullyVisibleShelf(
              key: const Key('whole-shelf-for-you-continue'),
              child: KeyedSubtree(
                key: focus.rowAnchorKey(continueRow),
                child: KeyedSubtree(
                  key: const Key('shelf-continue-watching'),
                  child: CompactShelf(
                    title: 'Continue Watching',
                    subtitle: continueOnRuh.isEmpty ? null : 'On Ruh',
                    subtitleDot: true,
                    scrollController: focus.rowScrollController(
                      continueRow,
                      itemExtent: cardExtent,
                    ),
                    cardHeight: continueHeight,
                    metrics: metrics,
                    emptyMessage:
                        'Programs you start in supported apps appear here.',
                    items: controller.continueWatching
                        .asMap()
                        .entries
                        .map(
                          (entry) => SizedBox(
                            key: ValueKey('continue-${entry.value.id}'),
                            width: cardWidth,
                            height: continueHeight,
                            child: ContinueCard(
                              item: entry.value,
                              onRuh: continueOnRuh.contains(entry.value.id),
                              metrics: metrics,
                              mediaHeight: mediaHeight,
                              focusNode:
                                  focus.itemNode(continueRow, entry.value.id),
                              onFocusChanged: (focused) => focus.rememberFocus(
                                HomeDestination.forYou,
                                continueRow,
                                entry.key,
                                focused,
                              ),
                              onKeyEvent: (node, event) => focus.handleRowKey(
                                HomeDestination.forYou,
                                continueRow,
                                node,
                                event,
                              ),
                              onPressed: () => onLaunch(
                                entry.value.title,
                                () => controller.launchContinue(entry.value),
                              ),
                              onLongPressed: () =>
                                  onContinueActions(entry.value),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ),
              ),
            ),
            SizedBox(height: metrics.shelfGap),
            if (controller.trendingRows.services case final trending?) ...[
              _buildTrending(trending),
              SizedBox(height: metrics.shelfGap),
            ],
            FullyVisibleShelf(
              key: const Key('whole-shelf-for-you-apps'),
              child: KeyedSubtree(
                key: focus.rowAnchorKey(appsRow),
                child: KeyedSubtree(
                  key: const Key('shelf-for-you-apps'),
                  child: _FocusInside(
                    builder: (context, rowFocused) => CompactShelf(
                      title: 'Apps',
                      scrollController: focus.rowScrollController(
                        appsRow,
                        itemExtent: appWidth + metrics.px(24),
                      ),
                      cardHeight: appHeight,
                      metrics: metrics,
                      items: controller.apps
                          .asMap()
                          .entries
                          .map(
                            (entry) => SizedBox(
                              key: ValueKey('for-you-app-${entry.value.id}'),
                              width: appWidth,
                              height: appHeight,
                              // Centred: the slot is wider than the circle, and a tight fit
                              // would stretch it into an oval.
                              child: Center(
                                child: AppCircle(
                                  app: entry.value,
                                  metrics: metrics,
                                  diameter: appDiameter,
                                  nameWidth: appWidth + metrics.px(16),
                                  showName: rowFocused,
                                  focusNode:
                                      focus.itemNode(appsRow, entry.value.id),
                                  onFocusChanged: (focused) =>
                                      focus.rememberFocus(
                                    HomeDestination.forYou,
                                    appsRow,
                                    entry.key,
                                    focused,
                                  ),
                                  onKeyEvent: (node, event) =>
                                      focus.handleRowKey(
                                    HomeDestination.forYou,
                                    appsRow,
                                    node,
                                    event,
                                  ),
                                  onPressed: () => onLaunch(
                                    entry.value.label,
                                    () => controller.launchApp(entry.value),
                                  ),
                                ),
                              ),
                            ),
                          )
                          .toList(growable: false),
                    ),
                  ),
                ),
              ),
            ),
            // The apps' names hang below the row while it has focus; this
            // room keeps them off the next row's title. It is not part of
            // the row's shelf, so the row still fits the screen at rest.
            SizedBox(
              height: metrics.shelfGap + AppCircle.nameHeight(metrics),
            ),
            FullyVisibleShelf(
              key: const Key('whole-shelf-for-you-history'),
              child: KeyedSubtree(
                key: focus.rowAnchorKey(historyRow),
                child: KeyedSubtree(
                  key: const Key('shelf-history'),
                  child: CompactShelf(
                    title: 'Finished or moved on',
                    subtitle: historyOnRuh.isEmpty ? null : 'On Ruh',
                    subtitleDot: true,
                    scrollController: focus.rowScrollController(
                      historyRow,
                      itemExtent: cardExtent,
                    ),
                    cardHeight: mediaHeight,
                    metrics: metrics,
                    emptyMessage:
                        'Finished and moved-on titles watched on this TV appear here automatically.',
                    items: controller.history
                        .asMap()
                        .entries
                        .map(
                          (entry) => SizedBox(
                            key: ValueKey('history-${entry.value.id}'),
                            width: cardWidth,
                            height: mediaHeight,
                            child: HistoryCard(
                              item: entry.value,
                              onRuh: historyOnRuh.contains(entry.value.id),
                              metrics: metrics,
                              focusNode:
                                  focus.itemNode(historyRow, entry.value.id),
                              onFocusChanged: (focused) => focus.rememberFocus(
                                HomeDestination.forYou,
                                historyRow,
                                entry.key,
                                focused,
                              ),
                              onKeyEvent: (node, event) => focus.handleRowKey(
                                HomeDestination.forYou,
                                historyRow,
                                node,
                                event,
                              ),
                              onPressed: () => onHistoryActions(entry.value),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The week's trending titles an app on this TV includes or plays free,
  /// as New's Ruh cards (a poster-only title is a poster card). For You has
  /// no hero, so the card carries the title and where it streams. The row
  /// peeks in under Continue Watching at rest, the Apps row below it.
  Widget _buildTrending(CatalogShelf shelf) {
    final cardHeight = metrics.px(TvCard.height);
    final gap = metrics.px(TvCard.gap);
    final widths = [
      for (final title in shelf.items)
        RuhCard.widthFor(
          title,
          height: cardHeight,
          wideWidth: metrics.px(TvCard.width),
        ),
    ];
    final starts = <double>[];
    var start = 0.0;
    for (final width in widths) {
      starts.add(start);
      start += width + gap;
    }
    return FullyVisibleShelf(
      key: const Key('whole-shelf-for-you-trending'),
      allowBottomPeek: true,
      child: KeyedSubtree(
        key: focus.rowAnchorKey(trendingRow),
        child: CompactShelf(
          key: const Key('shelf-for-you-trending'),
          title: shelf.title,
          subtitle: 'This week',
          scrollController: focus.rowScrollController(
            trendingRow,
            itemStarts: starts,
          ),
          cardHeight: cardHeight,
          metrics: metrics,
          items: shelf.items
              .asMap()
              .entries
              .map(
                (entry) => SizedBox(
                  key: ValueKey('for-you-trending-${entry.value.entryId}'),
                  width: widths[entry.key],
                  height: cardHeight,
                  child: RuhCard(
                    title: entry.value,
                    shelfTitle: shelf.title,
                    apps: controller.installedApps,
                    metrics: metrics,
                    focusNode: focus.itemNode(trendingRow, entry.value.entryId),
                    onFocusChanged: (focused) => focus.rememberFocus(
                      HomeDestination.forYou,
                      trendingRow,
                      entry.key,
                      focused,
                    ),
                    onKeyEvent: (node, event) => focus.handleRowKey(
                      HomeDestination.forYou,
                      trendingRow,
                      node,
                      event,
                    ),
                    onFocus: () {},
                    onPressed: () => onRuhTitle(entry.value, shelf),
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
  }
}

/// Builds [builder] with whether focus is inside it. For You's app row
/// shows the apps' names only while it has focus, as Google TV's apps row
/// does.
class _FocusInside extends StatefulWidget {
  const _FocusInside({required this.builder});

  final Widget Function(BuildContext context, bool focused) builder;

  @override
  State<_FocusInside> createState() => _FocusInsideState();
}

class _FocusInsideState extends State<_FocusInside> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (focused != _focused) setState(() => _focused = focused);
        },
        child: widget.builder(context, _focused),
      );
}
