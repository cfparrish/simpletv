/* Simple TV - GPL-3.0-or-later */

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../domain/models.dart';

/// One focusable row of a page: its key and the ids of its items, in order.
class FocusRowSpec {
  const FocusRowSpec(this.key, this.items);

  final String key;
  final List<String> items;
}

/// What the focus controller needs from the screen that owns it.
abstract interface class RemoteFocusHost {
  HomeDestination get destination;

  bool get mounted;

  /// False while a route (Settings, the title panel, a card menu) is open
  /// above the home screen; the remote belongs to it then.
  bool get isHomeRouteCurrent;

  /// The rows a destination shows right now, top to bottom.
  List<FocusRowSpec> rowsFor(HomeDestination destination);

  void selectDestination(HomeDestination destination);

  /// Leaves a full-screen preview; true when there was one to leave.
  bool exitFullScreen();

  /// Drops New's selected item when the top bar takes focus there.
  void clearNewSelection();
}

/// The remote-driven focus model of the home screen:
/// the focus nodes of the top bar, the Settings glyph and every
/// card; each row's remembered column; the page and row scroll controllers
/// and the anchors that keep a focused row in one stable slot; and the Left
/// and Up holds. The host supplies the rows and the destination.
class RemoteFocusController {
  RemoteFocusController(this.host) {
    FocusManager.instance.addEarlyKeyEventHandler(handleEarlyKeyEvent);
  }

  final RemoteFocusHost host;
  final FocusNode settingsNode = FocusNode(debugLabel: 'settings-button');
  final FocusNode quickSettingsNode =
      FocusNode(debugLabel: 'quick-settings-button');
  final Map<HomeDestination, FocusNode> _navigationNodes = {};
  final Map<String, Map<String, FocusNode>> _rowNodes = {};
  final Map<String, int> _rowMemory = {};
  final Map<HomeDestination, ScrollController> _pageScrollControllers = {};
  final Map<String, ScrollController> _rowScrollControllers = {};
  final Map<String, double> _rowItemExtents = {};
  final Map<String, List<double>> _rowItemStarts = {};
  final Map<String, GlobalKey> _rowAnchorKeys = {};

  /// The row each destination's page is anchored to, by row key.
  final Map<HomeDestination, String?> anchoredRows = {};
  Timer? _leftHoldTimer;
  Timer? _upHoldTimer;
  bool _leftHeld = false;
  bool _upHeld = false;
  bool _leftHoldTriggered = false;
  bool _upHoldTriggered = false;

  /// True while the top bar has focus: Left and Right then move between
  /// destinations and Down enters the content.
  bool navigationMode = true;

  /// The key of the row holding focus, or null in navigation mode.
  String? activeRowKey;

  void cancelHolds() {
    _leftHoldTimer?.cancel();
    _upHoldTimer?.cancel();
    _leftHeld = false;
    _upHeld = false;
    _leftHoldTriggered = false;
    _upHoldTriggered = false;
  }

  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(handleEarlyKeyEvent);
    _leftHoldTimer?.cancel();
    _upHoldTimer?.cancel();
    settingsNode.dispose();
    quickSettingsNode.dispose();
    for (final node in _navigationNodes.values) {
      node.dispose();
    }
    for (final row in _rowNodes.values) {
      for (final node in row.values) {
        node.dispose();
      }
    }
    for (final controller in _pageScrollControllers.values) {
      controller.dispose();
    }
    for (final controller in _rowScrollControllers.values) {
      controller.dispose();
    }
  }

  FocusNode navigationNode(HomeDestination destination) =>
      _navigationNodes.putIfAbsent(
        destination,
        () => FocusNode(debugLabel: 'nav-${destination.name}'),
      );

  FocusNode itemNode(String row, String item) => _rowNodes
      .putIfAbsent(row, () => {})
      .putIfAbsent(item, () => FocusNode(debugLabel: '$row-$item'));

  /// Disposes the nodes of cards that no destination lists any more. Row keys
  /// are unique across destinations, so a node is live when any destination
  /// still has its row and item, whether or not that destination is shown.
  void pruneRowNodes() {
    if (!host.mounted) return;
    final live = <String, Set<String>>{};
    for (final destination in HomeDestination.values) {
      for (final row in host.rowsFor(destination)) {
        live.putIfAbsent(row.key, () => {}).addAll(row.items);
      }
    }
    for (final row in _rowNodes.entries.toList(growable: false)) {
      final liveItems = live[row.key] ?? const <String>{};
      for (final entry in row.value.entries.toList(growable: false)) {
        if (liveItems.contains(entry.key)) continue;
        // A card fading out of the content switcher still owns its node for
        // a frame or two; it is collected on the next refresh instead.
        if (entry.value.context?.mounted == true) continue;
        row.value.remove(entry.key)!.dispose();
      }
      if (row.value.isEmpty) _rowNodes.remove(row.key);
    }
    recoverLostFocus();
  }

  /// When nothing in the home scope holds focus (a refresh removed the
  /// focused card, or a route above closed and found its card gone), the
  /// remote would go dead. Focus the row's remembered position when the row
  /// survives, else the destination tab. Nothing happens while a
  /// route is open above the home screen.
  void recoverLostFocus() {
    if (!host.mounted) return;
    final primary = FocusManager.instance.primaryFocus;
    if (primary != null && primary is! FocusScopeNode) return;
    if (!host.isHomeRouteCurrent) return;
    final rowKey = activeRowKey;
    if (rowKey != null) {
      final row = host
          .rowsFor(host.destination)
          .where((candidate) => candidate.key == rowKey)
          .firstOrNull;
      if (row != null) {
        focusRowItem(row, _rowMemory[rowKey] ?? 0);
        return;
      }
    }
    navigationMode = true;
    activeRowKey = null;
    navigationNode(host.destination).requestFocus();
  }

  ScrollController pageScrollController(HomeDestination destination) =>
      _pageScrollControllers.putIfAbsent(
        destination,
        () => ScrollController(debugLabel: '${destination.name}-page'),
      );

  /// The horizontal controller of [row]. A row of cards of one width gives
  /// [itemExtent], a card and its gap; a row of mixed widths gives
  /// [itemStarts], where each card starts. Either lets a card the row has
  /// not built be scrolled to.
  ScrollController rowScrollController(
    String row, {
    double? itemExtent,
    List<double>? itemStarts,
  }) {
    if (itemExtent != null) _rowItemExtents[row] = itemExtent;
    if (itemStarts != null) {
      _rowItemStarts[row] = itemStarts;
    } else {
      _rowItemStarts.remove(row);
    }
    return _rowScrollControllers.putIfAbsent(
      row,
      // Not kept in PageStorage. Every scrollable on a page shares the
      // page's one storage slot, so a row built or rebuilt there took the
      // offset some other row or the page itself had last saved, and opened
      // scrolled sideways. A row starts at its first card; focus moves it.
      () => ScrollController(
        debugLabel: '$row-horizontal',
        keepScrollOffset: false,
      ),
    );
  }

  GlobalKey rowAnchorKey(String row) =>
      _rowAnchorKeys.putIfAbsent(row, () => GlobalKey(debugLabel: row));

  void focusFirstContent(HomeDestination destination) {
    final rows = host.rowsFor(destination);
    if (rows.isEmpty) return;
    focusRowItem(rows.first, 0);
  }

  /// Focuses [row]'s item at [index], and always ends with the focus in
  /// [row]: a row the page has not built is scrolled into the page first,
  /// a card its row has not built is scrolled into the row first, and if
  /// that card is gone by then, the nearest card the row has built takes
  /// the focus. A request on a node that is not in the tree would only be
  /// deferred, and the key that asked for it would have done nothing.
  void focusRowItem(
    FocusRowSpec row,
    int index, {
    bool forceBuildBeforeFocus = false,
    int pageScrolls = 0,
  }) {
    if (row.items.isEmpty) return;
    final safeIndex = index.clamp(0, row.items.length - 1).toInt();
    navigationMode = false;
    final node = itemNode(row.key, row.items[safeIndex]);
    if (!forceBuildBeforeFocus && _isBuilt(node)) {
      node.requestFocus();
      return;
    }
    final controller = _rowScrollControllers[row.key];
    final itemStart = _itemStart(row.key, safeIndex);
    if (controller != null && controller.hasClients && itemStart != null) {
      final target = (itemStart - controller.position.viewportDimension * 0.04)
          .clamp(0.0, controller.position.maxScrollExtent)
          .toDouble();
      controller.jumpTo(target);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _focusNearestBuilt(row.key, safeIndex),
      );
      return;
    }
    // The page has not built the row: New builds only the rows near the
    // screen. Bring it into the page, then try again once it is built.
    if (pageScrolls < 3 && _scrollPageTo(row.key)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!host.mounted) return;
        final current = host
            .rowsFor(host.destination)
            .where((candidate) => candidate.key == row.key)
            .firstOrNull;
        if (current == null) return;
        focusRowItem(
          current,
          safeIndex,
          forceBuildBeforeFocus: forceBuildBeforeFocus,
          pageScrolls: pageScrolls + 1,
        );
      });
      return;
    }
    node.requestFocus();
  }

  /// Where [index]'s card starts in [row], when the row has said.
  double? _itemStart(String row, int index) {
    final starts = _rowItemStarts[row];
    if (starts != null && index < starts.length) return starts[index];
    final extent = _rowItemExtents[row];
    return extent == null ? null : index * extent;
  }

  /// Whether [node]'s card is in the tree now. A node keeps the context of
  /// the last card that held it after that card is disposed (a row scrolled
  /// it away, or the page dropped the whole row), and a focus request on a
  /// node that is not in the tree is only deferred: nothing moves.
  static bool _isBuilt(FocusNode node) => node.context?.mounted ?? false;

  /// After a row scrolled to bring a card in: that card, or when it has
  /// left the row meanwhile, the nearest card the row has built.
  void _focusNearestBuilt(String rowKey, int index) {
    if (!host.mounted) return;
    final row = host
        .rowsFor(host.destination)
        .where((candidate) => candidate.key == rowKey)
        .firstOrNull;
    if (row == null || row.items.isEmpty) return;
    final nodes = _rowNodes[rowKey] ?? const <String, FocusNode>{};
    final start = index.clamp(0, row.items.length - 1).toInt();
    for (var distance = 0; distance < row.items.length; distance++) {
      for (final at in {start - distance, start + distance}) {
        if (at < 0 || at >= row.items.length) continue;
        final node = nodes[row.items[at]];
        if (node != null && _isBuilt(node) && node.canRequestFocus) {
          node.requestFocus();
          return;
        }
      }
    }
  }

  /// Moves the page so that the row [rowKey] is built, when it is not. The
  /// row's offset is estimated from the rows that are built (a page's rows
  /// are one pitch apart); once the row has focus its anchoring places it
  /// exactly. True when the page moved.
  bool _scrollPageTo(String rowKey) {
    final page = pageScrollController(host.destination);
    if (!page.hasClients) return false;
    final rows = host.rowsFor(host.destination);
    final target = rows.indexWhere((row) => row.key == rowKey);
    if (target < 0) return false;
    final tops = <int, double>{};
    for (var index = 0; index < rows.length; index++) {
      final box =
          _rowAnchorKeys[rows[index].key]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) continue;
      tops[index] = viewport.getOffsetToReveal(box, 0).offset;
    }
    if (tops.length < 2) return false;
    final built = tops.keys.toList()..sort();
    final pitch =
        (tops[built.last]! - tops[built.first]!) / (built.last - built.first);
    if (pitch <= 0) return false;
    final nearest = built.reduce(
      (left, right) =>
          (left - target).abs() <= (right - target).abs() ? left : right,
    );
    final offset = (tops[nearest]! + (target - nearest) * pitch)
        .clamp(page.position.minScrollExtent, page.position.maxScrollExtent)
        .toDouble();
    if ((offset - page.position.pixels).abs() < 1) return false;
    page.jumpTo(offset);
    return true;
  }

  /// A card took or lost focus: remember the column, reveal the card in its
  /// row and anchor the row in the page's slot.
  void rememberFocus(
    HomeDestination destination,
    String row,
    int index,
    bool focused,
  ) {
    if (!focused) return;
    final previousIndex = _rowMemory[row];
    final returningToRow = activeRowKey != row;
    navigationMode = false;
    activeRowKey = row;
    _rowMemory[row] = index;
    _revealRowItem(
      row,
      index,
      previousIndex: previousIndex,
      returningToRow: returningToRow,
    );
    _anchorRow(destination, row);
  }

  void _revealRowItem(
    String row,
    int index, {
    required int? previousIndex,
    required bool returningToRow,
  }) {
    final spec = host
        .rowsFor(host.destination)
        .where((candidate) => candidate.key == row)
        .firstOrNull;
    if (spec == null || spec.items.isEmpty) return;
    final safeIndex = index.clamp(0, spec.items.length - 1).toInt();
    final item = spec.items[safeIndex];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!host.mounted) return;
      // The card may have left the row during the frame (a refresh, or the
      // viewer hiding it). A node keeps its context after its widget
      // unmounts, and asking that context for a render object throws.
      final card = _rowNodes[row]?[item]?.context;
      final controller = _rowScrollControllers[row];
      if (card == null || !card.mounted || controller == null) return;
      final renderObject = card.findRenderObject();
      if (!controller.hasClients || renderObject == null) return;
      final position = controller.position;
      const duration = Duration(milliseconds: 110);
      const curve = Curves.easeOutCubic;
      if (returningToRow || previousIndex == null) {
        unawaited(
          position.ensureVisible(
            renderObject,
            duration: duration,
            curve: curve,
            alignment: 0.04,
          ),
        );
        return;
      }
      // Toward an edge the card stops short of it by the row's own content
      // padding, the room the first and last cards have when the row is
      // scrolled to its ends: the focused card's scale and ring hang into
      // it, and the page clips at the row's edges.
      final viewport = RenderAbstractViewport.maybeOf(renderObject);
      if (viewport == null) return;
      final towardStart = safeIndex < previousIndex;
      final inset = _contentPadding(renderObject, start: towardStart);
      final reveal =
          viewport.getOffsetToReveal(renderObject, towardStart ? 0 : 1).offset;
      final target = (towardStart ? reveal - inset : reveal + inset)
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble();
      // Only ever toward revealing the card: one already clear of the edge
      // stays where it is.
      if (towardStart ? target >= position.pixels : target <= position.pixels) {
        return;
      }
      unawaited(position.animateTo(target, duration: duration, curve: curve));
    });
  }

  /// The row's content padding at its start or end, read from the row's own
  /// list so that it always matches what the row draws.
  static double _contentPadding(RenderObject card, {required bool start}) {
    for (RenderObject? node = card.parent; node != null; node = node.parent) {
      if (node is RenderSliverEdgeInsetsPadding) {
        return start ? node.beforePadding : node.afterPadding;
      }
      if (node is RenderAbstractViewport) break;
    }
    return 0;
  }

  void _anchorRow(HomeDestination destination, String row) {
    if (anchoredRows[destination] == row) return;
    anchoredRows[destination] = row;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!host.mounted || host.destination != destination) return;
      final controller = pageScrollController(destination);
      final renderObject = rowAnchorKey(row).currentContext?.findRenderObject();
      if (!controller.hasClients || renderObject == null) return;
      unawaited(
        controller.position.ensureVisible(
          renderObject,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          alignment: 0,
          alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
        ),
      );
    });
  }

  String? focusedRowKey() {
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null) return null;
    for (final row in _rowNodes.entries) {
      if (row.value.values.contains(primary)) return row.key;
    }
    return null;
  }

  /// Sees every key before the focused widget: the top bar's Left, Right
  /// and Down, the direction that leaves a full-screen preview, and the
  /// Left and Up holds.
  KeyEventResult handleEarlyKeyEvent(KeyEvent event) {
    // Settings, the title panel and the card menus are routes above the home
    // screen; while one is open the remote belongs to it.
    if (!host.isHomeRouteCurrent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final isDirection = key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    if (isDirection &&
        (event is KeyDownEvent || event is KeyRepeatEvent) &&
        host.exitFullScreen()) {
      return KeyEventResult.handled;
    }
    if (navigationMode && (event is KeyDownEvent || event is KeyRepeatEvent)) {
      if (key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.arrowRight) {
        _moveNavigation(key == LogicalKeyboardKey.arrowLeft ? -1 : 1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        focusFirstContent(host.destination);
        return KeyEventResult.handled;
      }
    }
    if (key != LogicalKeyboardKey.arrowLeft &&
        key != LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.ignored;
    }

    final isLeft = key == LogicalKeyboardKey.arrowLeft;
    final isHeld = isLeft ? _leftHeld : _upHeld;
    if (event is KeyRepeatEvent || (event is KeyDownEvent && isHeld)) {
      // Physical Android TV remotes repeat while a key remains down. Swallow
      // those repeats so one initial tap occurs before the hold action.
      return isHeld ? KeyEventResult.handled : KeyEventResult.ignored;
    }

    if (event is KeyUpEvent) {
      if (isLeft) {
        final triggered = _leftHoldTriggered;
        _leftHeld = false;
        _leftHoldTriggered = false;
        _leftHoldTimer?.cancel();
        _leftHoldTimer = null;
        if (triggered) return KeyEventResult.handled;
      } else {
        final triggered = _upHoldTriggered;
        _upHeld = false;
        _upHoldTriggered = false;
        _upHoldTimer?.cancel();
        _upHoldTimer = null;
        if (triggered) return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final rowKey = focusedRowKey();
    if (rowKey == null) return KeyEventResult.ignored;
    final destination = host.destination;
    if (isLeft) {
      _leftHeld = true;
      _leftHoldTriggered = false;
      _leftHoldTimer?.cancel();
      _leftHoldTimer = Timer(const Duration(milliseconds: 720), () {
        if (!host.mounted || !_leftHeld || host.destination != destination) {
          return;
        }
        final row = host
            .rowsFor(destination)
            .where((candidate) => candidate.key == rowKey)
            .firstOrNull;
        if (row != null) {
          _leftHoldTriggered = true;
          focusRowItem(row, 0, forceBuildBeforeFocus: true);
        }
      });
    } else {
      _upHeld = true;
      _upHoldTriggered = false;
      _upHoldTimer?.cancel();
      _upHoldTimer = Timer(const Duration(milliseconds: 720), () {
        if (!host.mounted || !_upHeld || host.destination != destination) {
          return;
        }
        _upHoldTriggered = true;
        navigationMode = true;
        activeRowKey = null;
        navigationNode(destination).requestFocus();
        if (destination == HomeDestination.newArrivals) {
          host.clearNewSelection();
        }
      });
    }
    // Let the first down event perform the ordinary one-item/one-row move.
    return KeyEventResult.ignored;
  }

  void _moveNavigation(int direction) {
    const destinations = HomeDestination.values;
    final targetIndex = destinations.indexOf(host.destination) + direction;
    if (targetIndex < 0 || targetIndex >= destinations.length) return;
    final target = destinations[targetIndex];
    host.selectDestination(target);
    navigationNode(target).requestFocus();
  }

  /// Keys on a destination in the top bar.
  KeyEventResult handleNavigationKey(
    HomeDestination destination,
    FocusNode node,
    KeyEvent event,
  ) {
    if (host.exitFullScreen()) {
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    navigationMode = true;
    activeRowKey = null;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      focusFirstContent(destination);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      // Up from the destinations reaches the header's Settings glyph; the
      // TV quick settings glyph is one Left from there.
      settingsNode.requestFocus();
      return KeyEventResult.handled;
    }
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    if (direction != 0) {
      const destinations = HomeDestination.values;
      final targetIndex = destinations.indexOf(destination) + direction;
      if (targetIndex < 0 || targetIndex >= destinations.length) {
        return KeyEventResult.handled;
      }
      final target = destinations[targetIndex];
      host.selectDestination(target);
      navigationNode(target).requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Keys on a card: Up and Down move between rows (restoring each row's
  /// remembered column), and Left or Right at a row's end stays put.
  KeyEventResult handleRowKey(
    HomeDestination destination,
    String rowKey,
    FocusNode node,
    KeyEvent event,
  ) {
    if (host.exitFullScreen()) {
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight &&
        (event is KeyDownEvent || event is KeyRepeatEvent)) {
      final row = host
          .rowsFor(destination)
          .where((candidate) => candidate.key == rowKey)
          .firstOrNull;
      final nodes = _rowNodes[rowKey];
      final current =
          row?.items.indexWhere((item) => nodes?[item] == node) ?? -1;
      if (row != null && current == row.items.length - 1) {
        return KeyEventResult.handled;
      }
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft &&
        (event is KeyDownEvent || event is KeyRepeatEvent)) {
      final row = host
          .rowsFor(destination)
          .where((candidate) => candidate.key == rowKey)
          .firstOrNull;
      final nodes = _rowNodes[rowKey];
      final current =
          row?.items.indexWhere((item) => nodes?[item] == node) ?? -1;
      if (current == 0) return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      _ => 0,
    };
    if (direction == 0) return KeyEventResult.ignored;

    final rows = host.rowsFor(destination);
    final current = rows.indexWhere((row) => row.key == rowKey);
    if (current < 0) return KeyEventResult.ignored;
    final target = current + direction;
    if (target < 0) {
      navigationNode(destination).requestFocus();
      return KeyEventResult.handled;
    }
    if (target >= rows.length) return KeyEventResult.handled;
    final targetRow = rows[target];
    focusRowItem(targetRow, _rowMemory[targetRow.key] ?? 0);
    return KeyEventResult.handled;
  }

  /// The Settings glyph sits above the top bar: Down or Left returns to the
  /// current destination, Up and Right stay put.
  KeyEventResult handleSettingsKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        navigationNode(host.destination).requestFocus();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
        quickSettingsNode.requestFocus();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowRight:
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// The TV quick settings glyph sits left of Settings: Right returns to
  /// Settings, Down to the current destination, Up and Left stay put.
  KeyEventResult handleQuickSettingsKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        navigationNode(host.destination).requestFocus();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
        settingsNode.requestFocus();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowLeft:
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void handleSettingsFocus(bool focused) {
    if (!focused) return;
    // Not a destination: Left and Right must not switch pages from here.
    navigationMode = false;
    activeRowKey = null;
  }

  /// After a panel opened from a card closes. Flutter hands focus back to
  /// that card, or, when a refresh removed it meanwhile, to whatever the
  /// scope focused before it (usually the destination tab). The row's
  /// remembered position is the better landing while the row survives;
  /// the tab is the fallback when it does not.
  void restoreRowFocus(String? rowKey, String itemId) {
    if (!host.mounted) return;
    if (rowKey != null) {
      final card = _rowNodes[rowKey]?[itemId];
      if (card != null && card.hasPrimaryFocus) return;
      final row = host
          .rowsFor(host.destination)
          .where((candidate) => candidate.key == rowKey)
          .firstOrNull;
      if (row != null) {
        focusRowItem(row, _rowMemory[rowKey] ?? 0);
        return;
      }
    }
    recoverLostFocus();
  }
}
