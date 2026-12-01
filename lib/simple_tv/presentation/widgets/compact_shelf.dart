/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../tv_design.dart';

/// A titled horizontal row of cards. The title may carry a source pill
/// ("Ruh" with its green dot, or a provider's name).
class CompactShelf extends StatelessWidget {
  const CompactShelf({
    super.key,
    required this.title,
    required this.items,
    required this.cardHeight,
    required this.metrics,
    this.subtitle,
    this.subtitleDot = false,
    this.emptyMessage,
    this.scrollController,
  });

  final String title;
  final String? subtitle;

  /// Marks the subtitle pill with the Ruh dot.
  final bool subtitleDot;
  final List<Widget> items;
  final double cardHeight;
  final TvMetrics metrics;
  final String? emptyMessage;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                title,
                style: tvText(
                  size: metrics.px(28),
                  weight: FontWeight.w700,
                  letterSpacing: metrics.px(-0.28),
                ),
              ),
              if (subtitle case final value? when value.isNotEmpty) ...[
                SizedBox(width: metrics.px(14)),
                _SourcePill(label: value, dot: subtitleDot, metrics: metrics),
              ],
            ],
          ),
          SizedBox(height: metrics.shelfTitleGap),
          if (items.isEmpty)
            _EmptyShelf(
              height: cardHeight,
              message: emptyMessage ?? 'Nothing to show yet.',
              metrics: metrics,
            )
          else
            SizedBox(
              height: cardHeight,
              child: ListView.separated(
                controller: scrollController,
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: EdgeInsets.symmetric(
                  horizontal: metrics.focusPadding + metrics.px(12),
                ),
                // Two of the widest cards past each edge stay built: Left
                // and Right move focus only to a card that exists, so a
                // quick run of presses would otherwise stop at the edge of
                // what was built while the row was still scrolling.
                cacheExtent: metrics.px(1100),
                itemCount: items.length,
                separatorBuilder: (_, __) => SizedBox(width: metrics.px(24)),
                itemBuilder: (_, index) => items[index],
                // A list matches its children by index unless told otherwise,
                // so a card whose position shifted (a row refreshed, an item
                // removed before it) would be torn down and rebuilt, and a
                // focused card rebuilt that way forgets it is focused. Keys
                // keep each card's element, and its state, where it is.
                findChildIndexCallback: (key) => _delegateIndexOf(key),
              ),
            ),
        ],
      );

  /// The separated list's delegate index of the item carrying [key]: items
  /// sit at the even indices, separators at the odd ones.
  int? _delegateIndexOf(Key key) {
    for (var index = 0; index < items.length; index++) {
      if (items[index].key == key) return index * 2;
    }
    return null;
  }
}

class _SourcePill extends StatelessWidget {
  const _SourcePill({
    required this.label,
    required this.dot,
    required this.metrics,
  });

  final String label;
  final bool dot;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: TvColors.pill,
          borderRadius: BorderRadius.circular(metrics.px(999)),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            metrics.px(11),
            metrics.px(5),
            metrics.px(13),
            metrics.px(5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dot) ...[
                RuhDot(size: metrics.px(9)),
                SizedBox(width: metrics.px(8)),
              ],
              Text(
                label,
                style: tvText(
                  size: metrics.px(17),
                  weight: FontWeight.w600,
                  color: TvColors.muted,
                ),
              ),
            ],
          ),
        ),
      );
}

/// The green dot that marks what comes from the viewer's Ruh account.
const ruhCardDotKey = Key('ruh-card-dot');

/// The mark on a Continue Watching or Finished card whose title is on Ruh,
/// so its panel has Rate and Lists: a quarter of an app chip's
/// height (7 of 28), with a dark edge so it reads on any picture.
class RuhCardDot extends StatelessWidget {
  const RuhCardDot({super.key, required this.metrics});

  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        key: ruhCardDotKey,
        dimension: metrics.px(10),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: TvColors.ruh,
            shape: BoxShape.circle,
            border: Border.all(
              color: const Color(0xB3080A0E),
              width: metrics.px(1.5),
            ),
          ),
        ),
      );
}

class RuhDot extends StatelessWidget {
  const RuhDot({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: const DecoratedBox(
          decoration: BoxDecoration(
            color: TvColors.ruh,
            shape: BoxShape.circle,
          ),
        ),
      );
}

class _EmptyShelf extends StatelessWidget {
  const _EmptyShelf({
    required this.height,
    required this.message,
    required this.metrics,
  });

  final double height;
  final String message;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        width: metrics.px(620),
        padding: EdgeInsets.all(metrics.px(22)),
        decoration: BoxDecoration(
          color: const Color(0x5410141B),
          border: Border.all(color: TvColors.hairline),
          borderRadius: BorderRadius.circular(metrics.cornerRadius),
        ),
        alignment: Alignment.centerLeft,
        child: Text(
          message,
          style: tvText(
            size: metrics.px(20),
            weight: FontWeight.w500,
            color: TvColors.muted,
          ),
        ),
      );
}
