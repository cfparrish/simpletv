/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../ruh/ruh_models.dart';
import '../cards/ruh_card.dart';
import '../cards/shelf_card.dart';
import '../cards/video_card.dart';
import '../home_controller.dart';
import '../new_detail/hero_content.dart';
import '../remote_focus_controller.dart';
import '../tv_design.dart';
import '../widgets/compact_shelf.dart';
import '../widgets/fully_visible_shelf.dart';
import 'launch_callback.dart';

/// New: the week's trending rows first, then the linked account's
/// lists in the order set on the phone, then the provider channels.
class NewPage extends StatelessWidget {
  const NewPage({
    super.key,
    required this.controller,
    required this.focus,
    required this.metrics,
    required this.onLaunch,
    required this.onFocusSubject,
    required this.onRowsOnly,
    required this.onRuhTitle,
  });

  final HomeController controller;
  final RemoteFocusController focus;
  final TvMetrics metrics;
  final LaunchCallback onLaunch;

  /// A card took focus: the hero follows it.
  final ValueChanged<HeroSubject> onFocusSubject;

  /// A card on one of YouTube's rows took focus: no hero, and the rows move
  /// up to [rowsOnlyTop].
  final VoidCallback onRowsOnly;

  /// Select on a catalog card: the title panel, with the shelf it is on.
  final void Function(CatalogTitle title, CatalogShelf shelf) onRuhTitle;

  /// The landscape cards' size and the space between two of them.
  static const cardWidth = TvCard.width;
  static const cardHeight = TvCard.height;
  static const cardGap = TvCard.gap;

  /// Where the rows start while a YouTube row has focus and the hero steps
  /// aside: under the top bar, where the Apps grid starts.
  static const rowsOnlyTop = 178.0;

  static String ruhRowKey(CatalogShelf shelf) => 'ruh-${shelf.listId}';

  static String channelRowKey(ArrivalChannel channel) => 'new-${channel.id}';

  /// The rows the page shows for [controller]'s data, top to bottom.
  static List<FocusRowSpec> rows(HomeController controller) => [
        for (final shelf in controller.newCatalogShelves)
          if (shelf.items.isNotEmpty)
            FocusRowSpec(
              ruhRowKey(shelf),
              shelf.items.map((item) => item.entryId).toList(),
            ),
        for (final channel in controller.arrivalChannels)
          if (channel.items.isNotEmpty)
            FocusRowSpec(
              channelRowKey(channel),
              channel.items.map((item) => item.id).toList(),
            ),
      ];

  @override
  Widget build(BuildContext context) {
    final ruhShelves = controller.newCatalogShelves
        .where((shelf) => shelf.items.isNotEmpty)
        .toList(growable: false);
    final cardHeight = metrics.px(NewPage.cardHeight);
    // The week's trending titles come first (on this TV's services, then to
    // buy), then the linked account's lists in the order set on the phone;
    // the provider channels follow as before. Each shelf is built only when
    // it is near the screen: twenty lists of two hundred titles must not
    // all be laid out to show the first two.
    final shelves = <(String, Widget Function())>[
      for (final shelf in ruhShelves)
        (ruhRowKey(shelf), () => _buildRuhShelf(shelf, cardHeight)),
      for (final channel in controller.arrivalChannels)
        (
          channelRowKey(channel),
          () => _buildProviderShelf(channel, cardHeight),
        ),
    ];
    Key rowKey(int index) => ValueKey('new-row-${shelves[index].$1}');
    return FocusTraversalGroup(
      key: const Key('new-content'),
      policy: ReadingOrderTraversalPolicy(),
      child: ListView.builder(
        key: const PageStorageKey('new-scroll'),
        controller: focus.pageScrollController(HomeDestination.newArrivals),
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.only(
          top: metrics.focusPadding,
          // Trailing room for the final shelf to take the same locked slot
          // as every shelf before it, measured against the tallest the page
          // gets (under the top bar, 902 px, while a video row has focus).
          // A row anchored while the page is changing height (from a video
          // row down to the next row) is anchored against that height, and
          // with less room the scroll would stop short of the row.
          bottom: metrics.px(620),
        ),
        // One shelf past the screen each way stays built: the focus
        // controller moves to the row above or below the focused one by
        // its node, which must have an element to be focused or scrolled
        // to, and a shelf (title, cards and gap) is up to about 500 px tall.
        cacheExtent: metrics.px(520),
        // No repaint boundary per shelf. A FullyVisibleShelf decides when it
        // paints whether it is whole on the screen; inside its own boundary
        // a shelf painted while crossing the top edge kept an empty layer
        // that later scroll frames only moved, and stayed blank. Without
        // one, every scroll frame repaints the shelves and they decide
        // again; each card keeps its own boundary in its row.
        addRepaintBoundaries: false,
        itemCount: shelves.length,
        itemBuilder: (context, index) => KeyedSubtree(
          key: rowKey(index),
          child: Padding(
            padding: EdgeInsets.only(
              bottom: index == shelves.length - 1 ? 0 : metrics.shelfGap,
            ),
            child: shelves[index].$2(),
          ),
        ),
        // Keyed, so a shelf keeps its element (and its cards their focus
        // state) when a shelf before it comes or goes.
        findChildIndexCallback: (key) {
          for (var index = 0; index < shelves.length; index++) {
            if (rowKey(index) == key) return index;
          }
          return null;
        },
      ),
    );
  }

  Widget _buildRuhShelf(CatalogShelf shelf, double cardHeight) {
    final rowKey = ruhRowKey(shelf);
    // Landscape cards are the provider rows' size; a poster-only title is a
    // poster at the same height, so the row mixes the two shapes.
    final gap = metrics.px(cardGap);
    final widths = [
      for (final title in shelf.items)
        RuhCard.widthFor(
          title,
          height: cardHeight,
          wideWidth: metrics.px(cardWidth),
        ),
    ];
    final starts = <double>[];
    var start = 0.0;
    for (final width in widths) {
      starts.add(start);
      start += width + gap;
    }
    return FullyVisibleShelf(
      key: Key('whole-shelf-$rowKey'),
      allowBottomPeek: true,
      child: KeyedSubtree(
        key: focus.rowAnchorKey(rowKey),
        child: CompactShelf(
          key: Key('ruh-shelf-${shelf.listId}'),
          title: shelf.title,
          // A trending row is TMDB's week; only the account's lists are Ruh.
          subtitle:
              shelf.kind == CatalogShelfKind.trending ? 'This week' : 'Ruh',
          subtitleDot: shelf.kind != CatalogShelfKind.trending,
          scrollController: focus.rowScrollController(
            rowKey,
            itemStarts: starts,
          ),
          cardHeight: cardHeight,
          metrics: metrics,
          items: shelf.items
              .asMap()
              .entries
              .map(
                (entry) => SizedBox(
                  key: ValueKey(
                    'ruh-title-${shelf.listId}-${entry.value.entryId}',
                  ),
                  width: widths[entry.key],
                  height: cardHeight,
                  child: RuhCard(
                    title: entry.value,
                    shelfTitle: shelf.title,
                    apps: controller.installedApps,
                    metrics: metrics,
                    focusNode: focus.itemNode(rowKey, entry.value.entryId),
                    onFocusChanged: (focused) => focus.rememberFocus(
                      HomeDestination.newArrivals,
                      rowKey,
                      entry.key,
                      focused,
                    ),
                    onKeyEvent: (node, event) => focus.handleRowKey(
                      HomeDestination.newArrivals,
                      rowKey,
                      node,
                      event,
                    ),
                    onFocus: () => onFocusSubject(
                      CatalogSubject(
                        listId: shelf.listId,
                        entryId: entry.value.entryId,
                      ),
                    ),
                    onPressed: () => onRuhTitle(entry.value, shelf),
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
  }

  Widget _buildProviderShelf(ArrivalChannel channel, double cardHeight) {
    if (channel.isVideoRow) return _buildVideoShelf(channel);
    final rowKey = channelRowKey(channel);
    // A channel named after its app ("Prime Video") would otherwise print
    // the provider twice in the heading.
    final subtitle = channel.providerName.trim().toLowerCase() ==
            channel.title.trim().toLowerCase()
        ? null
        : channel.providerName;
    return FullyVisibleShelf(
      key: Key('whole-shelf-$rowKey'),
      allowBottomPeek: true,
      child: KeyedSubtree(
        key: focus.rowAnchorKey(rowKey),
        child: CompactShelf(
          key: Key('new-channel-${channel.id}'),
          title: channel.title,
          scrollController: focus.rowScrollController(
            rowKey,
            itemExtent: metrics.px(cardWidth + cardGap),
          ),
          subtitle: subtitle,
          cardHeight: cardHeight,
          metrics: metrics,
          items: channel.items
              .asMap()
              .entries
              .map(
                (entry) => SizedBox(
                  key: ValueKey('arrival-${entry.value.id}'),
                  width: metrics.px(cardWidth),
                  height: cardHeight,
                  child: ShelfCard(
                    artwork: entry.value.artwork,
                    title: entry.value.title,
                    semanticLabel:
                        '${entry.value.title}, ${entry.value.providerName}',
                    fallbackLabel: entry.value.providerName,
                    previewVideoUri: entry.value.previewVideoUri,
                    previewBadgeKey: Key('preview-available-${entry.value.id}'),
                    metrics: metrics,
                    focusNode: focus.itemNode(rowKey, entry.value.id),
                    onFocusChanged: (focused) => focus.rememberFocus(
                      HomeDestination.newArrivals,
                      rowKey,
                      entry.key,
                      focused,
                    ),
                    onKeyEvent: (node, event) => focus.handleRowKey(
                      HomeDestination.newArrivals,
                      rowKey,
                      node,
                      event,
                    ),
                    onFocus: () =>
                        onFocusSubject(ArrivalSubject(entry.value.id)),
                    onPressed: () => onLaunch(
                      entry.value.title,
                      () => controller.launchArrival(entry.value),
                    ),
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
  }

  /// One of YouTube's rows, as Google TV draws them: three and a quarter
  /// large cards with the title under each, and no hero above.
  Widget _buildVideoShelf(ArrivalChannel channel) {
    final rowKey = channelRowKey(channel);
    final subtitle = channel.providerName.trim().toLowerCase() ==
            channel.title.trim().toLowerCase()
        ? null
        : channel.providerName;
    return FullyVisibleShelf(
      key: Key('whole-shelf-$rowKey'),
      allowBottomPeek: true,
      child: KeyedSubtree(
        key: focus.rowAnchorKey(rowKey),
        child: CompactShelf(
          key: Key('new-channel-${channel.id}'),
          title: channel.title,
          scrollController: focus.rowScrollController(
            rowKey,
            itemExtent: metrics.px(VideoCard.width + cardGap),
          ),
          subtitle: subtitle,
          cardHeight: metrics.px(VideoCard.height),
          metrics: metrics,
          items: channel.items
              .asMap()
              .entries
              .map(
                (entry) => SizedBox(
                  key: ValueKey('arrival-${entry.value.id}'),
                  width: metrics.px(VideoCard.width),
                  height: metrics.px(VideoCard.height),
                  child: VideoCard(
                    item: entry.value,
                    metrics: metrics,
                    focusNode: focus.itemNode(rowKey, entry.value.id),
                    onFocusChanged: (focused) => focus.rememberFocus(
                      HomeDestination.newArrivals,
                      rowKey,
                      entry.key,
                      focused,
                    ),
                    onKeyEvent: (node, event) => focus.handleRowKey(
                      HomeDestination.newArrivals,
                      rowKey,
                      node,
                      event,
                    ),
                    onFocus: onRowsOnly,
                    onPressed: () => onLaunch(
                      entry.value.title,
                      () => controller.launchArrival(entry.value),
                    ),
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
  }
}
