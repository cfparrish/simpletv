/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../app_tiles.dart';
import '../home_controller.dart';
import '../remote_focus_controller.dart';
import '../tv_design.dart';
import '../widgets/fully_visible_shelf.dart';
import 'launch_callback.dart';

/// Apps: the viewer's apps as circles in rows of six, each named under its
/// circle, a still grid while every row fits on the screen.
class AppsPage extends StatelessWidget {
  const AppsPage({
    super.key,
    required this.controller,
    required this.focus,
    required this.metrics,
    required this.onLaunch,
  });

  final HomeController controller;
  final RemoteFocusController focus;
  final TvMetrics metrics;
  final LaunchCallback onLaunch;

  static String rowKeyFor(int rowIndex) => 'apps-grid-$rowIndex';

  /// Circles to a row.
  static const columns = 6;

  /// The rows the page shows for [controller]'s data, top to bottom.
  static List<FocusRowSpec> rows(HomeController controller) => [
        for (var start = 0; start < controller.apps.length; start += columns)
          FocusRowSpec(
            rowKeyFor(start ~/ columns),
            controller.apps
                .skip(start)
                .take(columns)
                .map((app) => app.id)
                .toList(),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    final pageController = focus.pageScrollController(HomeDestination.apps);
    final gap = metrics.px(32);
    final diameter = metrics.px(172);
    final rows = <List<InstalledApp>>[
      for (var start = 0; start < controller.apps.length; start += columns)
        controller.apps.skip(start).take(columns).toList(growable: false),
    ];
    return FocusTraversalGroup(
      key: const Key('apps-content'),
      policy: ReadingOrderTraversalPolicy(),
      child: SingleChildScrollView(
        key: const PageStorageKey('apps-grid'),
        controller: pageController,
        padding: EdgeInsets.only(
          left: gap,
          right: gap,
          top: metrics.focusPadding,
          bottom: metrics.focusPadding,
        ),
        physics: const ClampingScrollPhysics(),
        child: Column(
          children: [
            for (final rowEntry in rows.asMap().entries) ...[
              Builder(
                builder: (context) {
                  final rowIndex = rowEntry.key;
                  final row = rowEntry.value;
                  final rowKey = rowKeyFor(rowIndex);
                  return FullyVisibleShelf(
                    key: Key('whole-shelf-$rowKey'),
                    child: KeyedSubtree(
                      key: focus.rowAnchorKey(rowKey),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final cellWidth = constraints.maxWidth / columns;
                          return SizedBox(
                            height: diameter + AppCircle.nameHeight(metrics),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final appEntry in row.asMap().entries)
                                  SizedBox(
                                    key: ValueKey('app-${appEntry.value.id}'),
                                    width: cellWidth,
                                    child: Align(
                                      alignment: Alignment.topCenter,
                                      child: AppCircle(
                                        app: appEntry.value,
                                        metrics: metrics,
                                        diameter: diameter,
                                        nameWidth: cellWidth - metrics.px(16),
                                        focusNode: focus.itemNode(
                                          rowKey,
                                          appEntry.value.id,
                                        ),
                                        onFocusChanged: (focused) =>
                                            focus.rememberFocus(
                                          HomeDestination.apps,
                                          rowKey,
                                          appEntry.key,
                                          focused,
                                        ),
                                        onKeyEvent: (node, event) =>
                                            focus.handleRowKey(
                                          HomeDestination.apps,
                                          rowKey,
                                          node,
                                          event,
                                        ),
                                        onPressed: () => onLaunch(
                                          appEntry.value.label,
                                          () => controller
                                              .launchApp(appEntry.value),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
              if (rowEntry.key != rows.length - 1) SizedBox(height: gap),
            ],
          ],
        ),
      ),
    );
  }
}
