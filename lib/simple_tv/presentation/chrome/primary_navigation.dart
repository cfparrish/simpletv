/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../tv_design.dart';
import '../widgets/tv_focus_surface.dart';

const primaryNavigationKey = Key('primary-navigation');

/// The top bar: For You, New and Apps in a glass pill. The focused tab is
/// filled with ink; the current tab, while focus is elsewhere, a light
/// glass. Focusing a destination selects it; the key handling
/// belongs to the remote-focus controller.
class PrimaryNavigation extends StatelessWidget {
  const PrimaryNavigation({
    super.key,
    required this.destination,
    required this.metrics,
    required this.onSelected,
    required this.nodeFor,
    required this.onKeyEvent,
  });

  final HomeDestination destination;
  final TvMetrics metrics;
  final ValueChanged<HomeDestination> onSelected;
  final FocusNode Function(HomeDestination) nodeFor;
  final KeyEventResult Function(
    HomeDestination,
    FocusNode,
    KeyEvent,
  ) onKeyEvent;

  @override
  Widget build(BuildContext context) => Positioned(
        top: metrics.px(44),
        left: 0,
        right: 0,
        height: metrics.px(68),
        child: Center(
          child: Container(
            key: primaryNavigationKey,
            padding: EdgeInsets.all(metrics.px(6)),
            decoration: BoxDecoration(
              color: TvColors.glass,
              border: Border.all(color: TvColors.hairline),
              borderRadius: BorderRadius.circular(metrics.px(40)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _NavItem(
                  label: 'For You',
                  icon: Icons.home_outlined,
                  destination: HomeDestination.forYou,
                  selected: destination == HomeDestination.forYou,
                  metrics: metrics,
                  onSelected: onSelected,
                  focusNode: nodeFor(HomeDestination.forYou),
                  onKeyEvent: onKeyEvent,
                ),
                SizedBox(width: metrics.px(4)),
                _NavItem(
                  label: 'New',
                  icon: Icons.auto_awesome,
                  destination: HomeDestination.newArrivals,
                  selected: destination == HomeDestination.newArrivals,
                  metrics: metrics,
                  onSelected: onSelected,
                  focusNode: nodeFor(HomeDestination.newArrivals),
                  onKeyEvent: onKeyEvent,
                ),
                SizedBox(width: metrics.px(4)),
                _NavItem(
                  label: 'Apps',
                  icon: Icons.grid_view_outlined,
                  destination: HomeDestination.apps,
                  selected: destination == HomeDestination.apps,
                  metrics: metrics,
                  onSelected: onSelected,
                  focusNode: nodeFor(HomeDestination.apps),
                  onKeyEvent: onKeyEvent,
                ),
              ],
            ),
          ),
        ),
      );
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.destination,
    required this.selected,
    required this.metrics,
    required this.onSelected,
    required this.focusNode,
    required this.onKeyEvent,
  });

  final String label;
  final IconData icon;
  final HomeDestination destination;
  final bool selected;
  final TvMetrics metrics;
  final ValueChanged<HomeDestination> onSelected;
  final FocusNode focusNode;
  final KeyEventResult Function(
    HomeDestination,
    FocusNode,
    KeyEvent,
  ) onKeyEvent;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    final fill = _focused
        ? TvColors.ink
        : widget.selected
            ? TvColors.glassCurrent
            : Colors.transparent;
    final foreground = _focused
        ? TvColors.onInk
        : widget.selected
            ? TvColors.ink
            : TvColors.muted;
    return SizedBox(
      key: Key('nav-${widget.destination.name}'),
      height: metrics.px(56),
      child: TvFocusSurface(
        focusNode: widget.focusNode,
        autofocus: widget.selected,
        borderRadius: BorderRadius.circular(metrics.px(28)),
        focusScale: 1,
        focusRingWidth: 0,
        restingBorder: false,
        semanticLabel: widget.label,
        onPressed: () => widget.onSelected(widget.destination),
        onFocusChanged: (focused) {
          setState(() => _focused = focused);
          if (focused) widget.onSelected(widget.destination);
        },
        onKeyEvent: (node, event) =>
            widget.onKeyEvent(widget.destination, node, event),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(horizontal: metrics.px(26)),
          color: fill,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, color: foreground, size: metrics.px(22)),
              SizedBox(width: metrics.px(10)),
              Text(
                widget.label,
                style: tvText(
                  size: metrics.px(22),
                  weight: FontWeight.w600,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
