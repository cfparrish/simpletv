/* Simple TV - GPL-3.0-or-later */

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../domain/repositories.dart';
import '../ruh/ruh_availability.dart';
import '../ruh/ruh_client.dart';
import '../ruh/ruh_format.dart';
import '../ruh/ruh_models.dart';
import '../ruh/ruh_shelves_repository.dart';
import 'tv_design.dart';
import 'widgets/card_art.dart';
import 'widgets/compact_shelf.dart';
import 'widgets/tv_focus_surface.dart';

const ruhPanelKey = Key('ruh-title-panel');
const ruhWatchButtonKey = Key('ruh-watch-button');
const ruhTrailerButtonKey = Key('ruh-trailer-button');
const ruhRateButtonKey = Key('ruh-rate-button');
const ruhListsButtonKey = Key('ruh-lists-button');
const ruhRaterKey = Key('ruh-rater');
const ruhListsViewKey = Key('ruh-lists-view');
const ruhMoveButtonKey = Key('ruh-move-button');
const ruhSecondMoveButtonKey = Key('ruh-move-button-2');
const ruhPlayButtonKey = Key('ruh-play-button');
const ruhPanelNoteKey = Key('ruh-panel-note');
const ruhPanelNoticeKey = Key('ruh-panel-notice');
const ruhPanelCreditKey = Key('ruh-panel-credit');

/// Whether the panel changed the account's ratings or lists while it was
/// open, so the caller can fetch the feed once afterwards. A change still
/// out when the panel closes counts once it lands; [settled] completes when
/// every one has.
class RuhPanelChanges {
  bool changed = false;
  final List<Future<void>> _writes = [];

  /// Counts [write] in: [changed] is set once it is saved.
  Future<TitleWriteResult> track(Future<TitleWriteResult> write) {
    _writes.add(
      write.then<void>(
        (result) {
          if (result is TitleWriteSaved) changed = true;
        },
        onError: (Object _) {},
      ),
    );
    return write;
  }

  Future<void> get settled => Future.wait(_writes);
}

/// A Continue Watching or Finished card's own action in its panel: it
/// moves the card to the other row, or off its row, and the panel closes
/// once it has.
@immutable
class PanelMove {
  const PanelMove({
    required this.icon,
    required this.label,
    required this.detail,
    required this.onMove,
  });

  final IconData icon;
  final String label;
  final String detail;
  final Future<void> Function() onMove;
}

/// Play on a Finished card: [onPlay] opens it, and answers whether
/// anything opened.
@immutable
class PanelPlay {
  const PanelPlay({required this.detail, required this.onPlay});

  final String detail;
  final Future<bool> Function() onPlay;
}

/// The app on this TV that has a catalog title ([name], as the TV calls
/// it): [onOpen] opens it, to search for the title there, and answers
/// whether it opened. The TV's own search no longer takes a title from
/// another app.
@immutable
class PanelOpenApp {
  const PanelOpenApp({required this.name, required this.onOpen});

  final String name;
  final Future<bool> Function() onOpen;
}

/// Opens the title panel over the page. Back closes it, and the dialog route
/// hands focus back to the card that opened it. The future completes once
/// the closing transition has finished, so the caller can check where focus
/// landed (the card may have left its shelf while the panel was open). With
/// [actions], the panel also offers Rate and Lists; [onChanged] runs once
/// after it closes if either changed anything. A catalog card's panel opens
/// the app that has the title ([openApp], when this TV has one). A
/// Continue Watching or Finished card's panel has no app to open or
/// Trailer ([offerWatch] false) and may carry a [note], Play ([play]) and
/// its [moves] (at most two).
Future<void> showRuhTitlePanel(
  BuildContext context, {
  required CatalogTitle title,
  required SystemServices services,
  String? shelfTitle,
  bool fromRuh = true,
  RuhTitleActions? actions,
  VoidCallback? onChanged,
  bool offerWatch = true,
  PanelOpenApp? openApp,
  String? note,
  PanelPlay? play,
  List<PanelMove> moves = const [],
}) async {
  final changes = RuhPanelChanges();
  final route = DialogRoute<void>(
    context: context,
    barrierColor: const Color(0xA3040609),
    builder: (_) => RuhTitlePanel(
      title: title,
      services: services,
      shelfTitle: shelfTitle,
      fromRuh: fromRuh,
      actions: actions,
      changes: changes,
      offerWatch: offerWatch,
      openApp: openApp,
      note: note,
      play: play,
      moves: moves,
    ),
  );
  await Navigator.of(context).push(route);
  await route.completed;
  // The feed is fetched after the last change lands, so the fetch sees it.
  unawaited(
    changes.settled.then((_) {
      if (changes.changed) onChanged?.call();
    }),
  );
}

/// Everything the feed knows about one title, in a panel on the right, with
/// Open (the app on this TV that has the title, to search for it there)
/// and Trailer (the YouTube app, by the feed's video id or by a search for
/// the title), and, on a linked TV, Rate and Lists side by side under
/// them. Rate opens a row of 1 to 10 on the account's score, or on 7; Lists
/// opens the account's lists, the ones holding the title first, where
/// Select adds or takes it off at once. Back leaves either view for the buttons, and from the buttons
/// closes the panel. The feed never carries an intent or a URL; both
/// launches are built here from the title and a validated YouTube id. The
/// panel calls Ruh once when it opens (for what Rate and Lists say) and once
/// per rating or list change, never while focus moves.
class RuhTitlePanel extends StatefulWidget {
  const RuhTitlePanel({
    super.key,
    required this.title,
    required this.services,
    this.shelfTitle,
    this.fromRuh = true,
    this.actions,
    this.changes,
    this.offerWatch = true,
    this.openApp,
    this.note,
    this.play,
    this.moves = const [],
  });

  final CatalogTitle title;
  final SystemServices services;

  /// Open, Trailer and where to watch: a catalog card's, not a Continue
  /// Watching or Finished card's.
  final bool offerWatch;

  /// The app Open opens; null leaves Open out (no app on this TV has the
  /// title).
  final PanelOpenApp? openApp;

  /// A line under the details: what Rate and Lists act on, or how to get
  /// them.
  final String? note;

  /// The card's move to the other row, under everything else.
  final PanelPlay? play;

  /// At most two, one under the other.
  final List<PanelMove> moves;

  /// The list the title was opened from, for the eyebrow.
  final String? shelfTitle;

  /// The row is one of the account's Ruh lists: the eyebrow carries the Ruh
  /// mark. The week's trending rows are TMDB's, and do not.
  final bool fromRuh;

  /// Rate and Lists; null leaves them out (a TV that is not linked).
  final RuhTitleActions? actions;

  /// Set when a rating or a list changed.
  final RuhPanelChanges? changes;

  @override
  State<RuhTitlePanel> createState() => _RuhTitlePanelState();
}

enum _Mode { buttons, rating, lists }

enum _Load { loading, loaded, notOnRuh, unavailable }

class _RuhTitlePanelState extends State<RuhTitlePanel> {
  final FocusNode _watchNode = FocusNode(debugLabel: 'ruh-watch');
  final FocusNode _trailerNode = FocusNode(debugLabel: 'ruh-trailer');
  final FocusNode _rateNode = FocusNode(debugLabel: 'ruh-rate');
  final FocusNode _listsNode = FocusNode(debugLabel: 'ruh-lists');
  final FocusNode _editorNode = FocusNode(debugLabel: 'ruh-editor');
  final FocusNode _playNode = FocusNode(debugLabel: 'ruh-play');
  final List<FocusNode> _moveNodes = [
    FocusNode(debugLabel: 'ruh-move'),
    FocusNode(debugLabel: 'ruh-move-2'),
  ];
  bool _moving = false;
  final GlobalKey _artKey = GlobalKey();
  final Map<String, GlobalKey> _rowKeys = {};
  String? _notice;
  bool _launching = false;
  _Mode _mode = _Mode.buttons;
  _Load _load = _Load.loading;
  RuhTitleState? _state;
  int _draft = 7;
  bool _saving = false;

  /// Whether the art was showing among the buttons when Rate or Lists
  /// opened; it keeps that place so the top of the panel does not move.
  bool _keepArt = true;

  /// A Select the editor saw go down; only its key-up saves or toggles, as
  /// on every other surface, so the key-up of the press that opened the
  /// view never acts in it.
  bool _editorSelectDown = false;

  /// The lists in the order they were shown when the view opened (holders
  /// first), and the ones that held the title then; a toggle never moves a
  /// row from its group.
  List<String> _listOrder = const [];
  Set<String> _heldAtOpen = const {};
  final Set<String> _pendingLists = {};
  int _listIndex = 0;

  @override
  void initState() {
    super.initState();
    if (widget.actions != null) unawaited(_loadState());
  }

  @override
  void dispose() {
    _watchNode.dispose();
    _trailerNode.dispose();
    _rateNode.dispose();
    _listsNode.dispose();
    _editorNode.dispose();
    _playNode.dispose();
    for (final node in _moveNodes) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _loadState() async {
    final result = await widget.actions!.titleState(widget.title.entryId);
    if (!mounted) return;
    setState(() {
      switch (result) {
        case TitleStateLoaded(:final state):
          _state = state;
          _load = _Load.loaded;
        case TitleNotOnRuh():
          _load = _Load.notOnRuh;
        case TitleStateUnavailable():
          _load = _Load.unavailable;
      }
    });
  }

  Future<void> _launch(
    Future<bool> Function() action,
    String unavailable,
  ) async {
    if (_launching) return;
    setState(() {
      _launching = true;
      _notice = null;
    });
    var launched = false;
    try {
      launched = await action();
    } on Object {
      launched = false;
    }
    if (!mounted) return;
    setState(() {
      _launching = false;
      _notice = launched ? null : unavailable;
    });
  }

  void _play() => unawaited(
        _launch(
          widget.play!.onPlay,
          'Could not open it on this TV',
        ),
      );

  void _open() {
    final app = widget.openApp;
    if (app == null) return;
    unawaited(_launch(app.onOpen, 'Could not open ${app.name} on this TV'));
  }

  void _trailer() => unawaited(
        _launch(
          () => switch (widget.title.trailerLaunch) {
            TrailerById(:final videoId) =>
              widget.services.playYouTubeTrailer(videoId),
            TrailerBySearch(:final title) =>
              widget.services.searchYouTubeTrailer(title),
          },
          'YouTube is not available on this TV',
        ),
      );

  String get _rateDetail => switch (_load) {
        _Load.loading => '1 to 10',
        _Load.loaded => switch (_state?.score) {
            final score? => 'You gave it $score',
            null => 'Not rated yet',
          },
        _Load.notOnRuh => 'Not on Ruh yet',
        _Load.unavailable => 'Not available now',
      };

  String get _listsDetail => switch (_load) {
        _Load.loading => 'Your lists',
        _Load.loaded => _holdingLine(_state?.listsHolding ?? 0),
        _Load.notOnRuh => 'Not on Ruh yet',
        _Load.unavailable => 'Not available now',
      };

  static String _holdingLine(int count) =>
      count == 0 ? 'Not in your lists' : 'In $count of your lists';

  /// Why Rate or Lists cannot open, or null when they can.
  String? get _blocked => switch (_load) {
        _Load.loading => 'One moment, Ruh is answering',
        _Load.loaded => null,
        _Load.notOnRuh => 'Ruh does not have this title yet',
        _Load.unavailable => 'Ruh is not answering right now',
      };

  bool get _artShowing => (_artKey.currentContext?.size?.height ?? 0) > 0;

  void _openRater() {
    if (_blocked ?? (_saving ? 'Saving your rating' : null)
        case final reason?) {
      setState(() => _notice = reason);
      return;
    }
    setState(() {
      _keepArt = _artShowing;
      _mode = _Mode.rating;
      _draft = _state?.score ?? 7;
      _notice = null;
    });
    _focusEditor();
  }

  void _openLists() {
    if (_blocked case final reason?) {
      setState(() => _notice = reason);
      return;
    }
    final lists = _state?.lists ?? const <RuhListChoice>[];
    if (lists.isEmpty) {
      setState(() => _notice = 'None of your lists can hold this yet');
      return;
    }
    setState(() {
      _keepArt = _artShowing;
      _mode = _Mode.lists;
      _listOrder = [
        for (final list in lists)
          if (list.hasTitle) list.listId,
        for (final list in lists)
          if (!list.hasTitle) list.listId,
      ];
      _heldAtOpen = {
        for (final list in lists)
          if (list.hasTitle) list.listId,
      };
      _listIndex = 0;
      _notice = null;
    });
    _focusEditor();
  }

  void _focusEditor() {
    _editorSelectDown = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editorNode.requestFocus();
    });
  }

  void _backToButtons() {
    final from = _mode;
    setState(() => _mode = _Mode.buttons);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      (from == _Mode.lists ? _listsNode : _rateNode).requestFocus();
    });
  }

  void _handleBack() {
    if (_mode == _Mode.buttons) {
      Navigator.of(context).pop();
    } else {
      _backToButtons();
    }
  }

  Future<void> _saveRating() async {
    final actions = widget.actions;
    final state = _state;
    if (actions == null || state == null || _saving) return;
    final score = _draft;
    setState(() {
      _saving = true;
      _notice = null;
    });
    final result = await _track(actions.rate(state.entryId, score));
    if (!mounted) return;
    switch (result) {
      case TitleWriteSaved():
        setState(() {
          _saving = false;
          _state = _state?.rated(score);
        });
        if (_mode == _Mode.rating) _backToButtons();
      case TitleWriteRefused(:final reason):
        setState(() {
          _saving = false;
          _notice = switch (reason) {
            'removed' => 'This rating was removed and cannot be changed here',
            'limited' => 'Too many changes for now. Try again later.',
            _ => 'Could not save the rating. Try again.',
          };
        });
    }
  }

  /// Counts a write in for the caller's feed fetch, before it is awaited:
  /// Back may close the panel while it is out.
  Future<TitleWriteResult> _track(Future<TitleWriteResult> write) =>
      widget.changes?.track(write) ?? write;

  /// Adds the title to the list or takes it off at once, and puts the row
  /// back if Ruh says no. A row with a change still out ignores Select.
  Future<void> _toggleList(int index) async {
    final actions = widget.actions;
    final state = _state;
    if (actions == null || state == null || index >= _listOrder.length) return;
    final listId = _listOrder[index];
    if (_pendingLists.contains(listId)) return;
    final list = state.lists.firstWhere((choice) => choice.listId == listId);
    final holds = !list.hasTitle;
    setState(() {
      _state = state.withList(listId, holds);
      _pendingLists.add(listId);
      _notice = null;
    });
    final result =
        await _track(actions.setList(state.entryId, listId, inList: holds));
    if (!mounted) return;
    setState(() {
      _pendingLists.remove(listId);
      if (result is! TitleWriteSaved) {
        _state = _state?.withList(listId, list.hasTitle);
        _notice = result is TitleWriteRefused && result.reason == 'limited'
            ? 'Too many changes for now. Try again later.'
            : 'Could not change ${list.title}. Try again.';
      }
    });
  }

  void _moveList(int step) {
    final last = math.max(0, _listOrder.length - 1);
    final next = (_listIndex + step).clamp(0, last);
    if (next == _listIndex) return;
    setState(() => _listIndex = next);
    final margin =
        TvMetrics.fromAvailable(MediaQuery.sizeOf(context)).px(_fadeExtent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _rowKeys[_listOrder[next]]?.currentContext;
      if (!mounted || row == null) return;
      _reveal(row, margin);
    });
  }

  /// Scrolls the lists just enough that the row (with its heading, if it
  /// has one) is whole and clear of the faded edges; at either end of the
  /// lists there is no fade to keep clear of.
  static void _reveal(BuildContext row, double margin) {
    final box = row.findRenderObject();
    final position = Scrollable.maybeOf(row)?.position;
    final viewport = box == null ? null : RenderAbstractViewport.maybeOf(box);
    if (box == null || position == null || viewport == null) return;
    final topAligned = viewport.getOffsetToReveal(box, 0).offset;
    final bottomAligned = viewport.getOffsetToReveal(box, 1).offset;
    final low = bottomAligned + margin;
    final high = topAligned - margin;
    final wanted = low <= high ? position.pixels.clamp(low, high) : topAligned;
    final target =
        wanted.clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((target - position.pixels).abs() < 0.5) return;
    unawaited(
      position.animateTo(
        target,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  /// The card's moves, at most two.
  List<PanelMove> get _moves => widget.moves.take(_moveNodes.length).toList();

  /// The panel's buttons, row by row: Play, Open, Trailer, Rate and Lists
  /// side by side, then the card's moves; each only when the panel has it.
  List<List<FocusNode>> get _buttonRows => [
        if (widget.play != null) [_playNode],
        if (widget.offerWatch && widget.openApp != null) [_watchNode],
        if (widget.offerWatch) [_trailerNode],
        if (widget.actions != null) [_rateNode, _listsNode],
        for (var index = 0; index < _moves.length; index++)
          [_moveNodes[index]],
      ];

  /// Up and Down move between the rows, Left and Right within one; Left and
  /// Right also move between Open and Trailer (as before). The edges stay
  /// put.
  KeyEventResult _buttonKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final up = key == LogicalKeyboardKey.arrowUp;
    final down = key == LogicalKeyboardKey.arrowDown;
    final left = key == LogicalKeyboardKey.arrowLeft;
    final right = key == LogicalKeyboardKey.arrowRight;
    if (!up && !down && !left && !right) return KeyEventResult.ignored;
    final rows = _buttonRows;
    final row = rows.indexWhere((candidate) => candidate.contains(node));
    if (row < 0) return KeyEventResult.handled;
    final column = rows[row].indexOf(node);
    FocusNode? nearest(int index) =>
        rows[index][math.min(column, rows[index].length - 1)];
    final target = switch (true) {
      _ when up && row > 0 => nearest(row - 1),
      _ when down && row < rows.length - 1 => nearest(row + 1),
      _ when right && column < rows[row].length - 1 => rows[row][column + 1],
      _ when left && column > 0 => rows[row][column - 1],
      _ when right && node == _watchNode => _trailerNode,
      _ when left && node == _trailerNode && widget.openApp != null =>
        _watchNode,
      _ => null,
    };
    target?.requestFocus();
    return KeyEventResult.handled;
  }

  Future<void> _move(PanelMove move) async {
    if (_moving) return;
    setState(() {
      _moving = true;
      _notice = null;
    });
    try {
      await move.onMove();
    } on Object {
      if (mounted) {
        setState(() {
          _moving = false;
          _notice = 'Could not move it. Try again.';
        });
      }
      return;
    }
    // The card has left its row: the panel goes with it.
    if (mounted) Navigator.of(context).pop();
  }

  /// The rater and the lists: the arrows choose, and Select saves or adds
  /// and removes on its key-up.
  KeyEventResult _editorKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (isTvSelectKey(key)) {
      if (event is KeyDownEvent) {
        _editorSelectDown = true;
      } else if (event is KeyUpEvent && _editorSelectDown) {
        _editorSelectDown = false;
        if (_mode == _Mode.rating) {
          unawaited(_saveRating());
        } else {
          unawaited(_toggleList(_listIndex));
        }
      }
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    switch (key) {
      case LogicalKeyboardKey.arrowLeft when _mode == _Mode.rating:
        if (!_saving) setState(() => _draft = math.max(1, _draft - 1));
      case LogicalKeyboardKey.arrowRight when _mode == _Mode.rating:
        if (!_saving) setState(() => _draft = math.min(10, _draft + 1));
      case LogicalKeyboardKey.arrowUp when _mode == _Mode.lists:
        _moveList(-1);
      case LogicalKeyboardKey.arrowDown when _mode == _Mode.lists:
        _moveList(1);
      case LogicalKeyboardKey.arrowUp ||
            LogicalKeyboardKey.arrowDown ||
            LogicalKeyboardKey.arrowLeft ||
            LogicalKeyboardKey.arrowRight:
        break;
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final metrics = TvMetrics.fromAvailable(MediaQuery.sizeOf(context));
    final px = metrics.px;
    final title = widget.title;
    final details = <String>[
      if (title.year case final year?) year,
      if (title.runtime case final runtime?)
        formatRuntime(runtime)
      else if (title.seasonCount case final seasons? when seasons > 0)
        formatSeasons(seasons),
    ];
    final eyebrow = switch (widget.shelfTitle) {
      final shelf? when !widget.fromRuh => shelf,
      final shelf? => '$shelf · Ruh',
      null => 'Ruh',
    };
    final trailerDetail = switch (title.trailerLaunch) {
      TrailerById() => 'Plays in YouTube',
      TrailerBySearch() => 'Searches YouTube',
    };
    final editing = _mode != _Mode.buttons;
    final rows = _buttonRows;
    final firstButton = rows.isEmpty ? null : rows.first.first;
    final state = _state;
    final footnoteStyle = tvText(size: px(17), color: TvColors.faint);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: Align(
        alignment: Alignment.centerRight,
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            key: ruhPanelKey,
            width: px(720),
            height: metrics.canvasSize.height,
            padding: EdgeInsets.fromLTRB(px(80), px(88), px(80), px(60)),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xF711151C), Color(0xFB0C0F14)],
              ),
              border: Border(left: BorderSide(color: Color(0x14FFFFFF))),
              boxShadow: [
                BoxShadow(
                  color: Color(0x80000000),
                  blurRadius: 80,
                  offset: Offset(-30, 0),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ClipRect(
                    child: CustomMultiChildLayout(
                      delegate: _PanelBodyLayout(
                        metrics,
                        keepArt: editing ? _keepArt : null,
                      ),
                      children: [
                        LayoutId(
                          id: _PanelPart.art,
                          child: ClipRRect(
                            key: _artKey,
                            borderRadius: BorderRadius.circular(px(12)),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CardArt(
                                  artwork: title.artwork,
                                  title: title.title,
                                  metrics: metrics,
                                ),
                                IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius:
                                          BorderRadius.circular(px(12)),
                                      border:
                                          Border.all(color: TvColors.hairline),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        LayoutId(
                          id: _PanelPart.eyebrow,
                          child: Row(
                            children: [
                              if (widget.fromRuh) ...[
                                RuhDot(size: px(9)),
                                SizedBox(width: px(10)),
                              ],
                              Flexible(
                                child: Text(
                                  eyebrow.toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tvText(
                                    size: px(17),
                                    weight: FontWeight.w700,
                                    color: TvColors.accent,
                                    letterSpacing: px(2.7),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        LayoutId(
                          id: _PanelPart.title,
                          child: Text(
                            title.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: tvText(
                              size: px(60),
                              weight: FontWeight.w800,
                              height: 1,
                              letterSpacing: px(-1.2),
                            ),
                          ),
                        ),
                        if (details.isNotEmpty)
                          LayoutId(
                            id: _PanelPart.details,
                            child: _DottedDetails(
                                details: details, metrics: metrics),
                          ),
                        if (widget.note case final note?)
                          LayoutId(
                            id: _PanelPart.note,
                            child: Text(
                              note,
                              key: ruhPanelNoteKey,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: tvText(
                                size: px(19),
                                weight: FontWeight.w500,
                                color: TvColors.muted,
                                height: 1.4,
                              ),
                            ),
                          ),
                        if (!editing) ...[
                          if (widget.play case final play?)
                            LayoutId(
                              id: _PanelPart.play,
                              child: _PanelAction(
                                key: ruhPlayButtonKey,
                                icon: Icons.play_arrow_rounded,
                                label: 'Play',
                                detail: play.detail,
                                metrics: metrics,
                                focusNode: _playNode,
                                autofocus: firstButton == _playNode,
                                onKeyEvent: _buttonKey,
                                onPressed: _play,
                              ),
                            ),
                          if (widget.offerWatch) ...[
                            if (widget.openApp case final app?)
                              LayoutId(
                                id: _PanelPart.watch,
                                child: _PanelAction(
                                  key: ruhWatchButtonKey,
                                  icon: Icons.open_in_new_rounded,
                                  label: 'Open ${app.name}',
                                  detail:
                                      'In the app, search for ${title.title}',
                                  metrics: metrics,
                                  focusNode: _watchNode,
                                  autofocus: firstButton == _watchNode,
                                  onKeyEvent: _buttonKey,
                                  onPressed: _open,
                                ),
                              ),
                            LayoutId(
                              id: _PanelPart.trailer,
                              child: _PanelAction(
                                key: ruhTrailerButtonKey,
                                icon: Icons.play_circle_outline_rounded,
                                label: 'Trailer',
                                detail: trailerDetail,
                                metrics: metrics,
                                focusNode: _trailerNode,
                                autofocus: firstButton == _trailerNode,
                                onKeyEvent: _buttonKey,
                                onPressed: _trailer,
                              ),
                            ),
                          ],
                          if (widget.actions != null)
                            LayoutId(
                              id: _PanelPart.ruh,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _PanelAction(
                                      key: ruhRateButtonKey,
                                      icon: Icons.star_outline_rounded,
                                      label: 'Rate',
                                      detail: _rateDetail,
                                      compact: true,
                                      metrics: metrics,
                                      focusNode: _rateNode,
                                      autofocus: firstButton == _rateNode,
                                      onKeyEvent: _buttonKey,
                                      onPressed: _openRater,
                                    ),
                                  ),
                                  SizedBox(
                                    width: px(_PanelBodyLayout._rowGap),
                                  ),
                                  Expanded(
                                    child: _PanelAction(
                                      key: ruhListsButtonKey,
                                      icon: Icons.playlist_add_rounded,
                                      label: 'Lists',
                                      detail: _listsDetail,
                                      compact: true,
                                      metrics: metrics,
                                      focusNode: _listsNode,
                                      onKeyEvent: _buttonKey,
                                      onPressed: _openLists,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (_moves.isNotEmpty)
                            LayoutId(
                              id: _PanelPart.move,
                              child: Column(
                                children: [
                                  for (final (index, move)
                                      in _moves.indexed) ...[
                                    if (index > 0)
                                      SizedBox(
                                        height: px(_PanelBodyLayout._rowGap),
                                      ),
                                    _PanelAction(
                                      key: index == 0
                                          ? ruhMoveButtonKey
                                          : ruhSecondMoveButtonKey,
                                      icon: move.icon,
                                      label: move.label,
                                      detail: move.detail,
                                      metrics: metrics,
                                      focusNode: _moveNodes[index],
                                      autofocus:
                                          firstButton == _moveNodes[index],
                                      onKeyEvent: _buttonKey,
                                      onPressed: () => unawaited(_move(move)),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                        ],
                        if (state != null && editing)
                          LayoutId(
                            id: _PanelPart.editor,
                            child: Focus(
                              focusNode: _editorNode,
                              onKeyEvent: _editorKey,
                              child: _mode == _Mode.rating
                                  ? _Rater(
                                      key: ruhRaterKey,
                                      score: _draft,
                                      saving: _saving,
                                      metrics: metrics,
                                    )
                                  : _ListsView(
                                      key: ruhListsViewKey,
                                      state: state,
                                      order: _listOrder,
                                      heldAtOpen: _heldAtOpen,
                                      focusedIndex: _listIndex,
                                      rowKeys: _rowKeys,
                                      heading: _holdingLine(state.listsHolding),
                                      metrics: metrics,
                                    ),
                            ),
                          ),
                        if (_notice case final notice?)
                          LayoutId(
                            id: _PanelPart.notice,
                            child: Text(
                              notice,
                              key: ruhPanelNoticeKey,
                              style: tvText(
                                size: px(19),
                                weight: FontWeight.w600,
                                color: TvColors.accent,
                              ),
                            ),
                          ),
                        if (title.watch case final watch?
                            when !editing && widget.offerWatch)
                          LayoutId(
                            id: _PanelPart.availability,
                            // Cut at the bottom only when even the art's room
                            // is not enough; the credit in the footer never is.
                            child: SingleChildScrollView(
                              physics: const NeverScrollableScrollPhysics(),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'WHERE TO WATCH',
                                    style: tvText(
                                      size: px(15),
                                      weight: FontWeight.w700,
                                      color: TvColors.faint,
                                      letterSpacing: px(2.4),
                                    ),
                                  ),
                                  SizedBox(height: px(14)),
                                  _WhereToWatch(watch: watch, metrics: metrics),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: px(18)),
                ...switch (_mode) {
                  _Mode.buttons => [
                      if (title.watch case final watch?
                          when widget.offerWatch) ...[
                        Text(
                          justWatchLine(watch.checkedAt),
                          key: ruhPanelCreditKey,
                          style: footnoteStyle,
                        ),
                        SizedBox(height: px(10)),
                      ],
                      _BackLine(label: 'Back to close', metrics: metrics),
                    ],
                  _Mode.rating => [
                      Text('Saved to Ruh as your rating', style: footnoteStyle),
                      SizedBox(height: px(10)),
                      _BackLine(label: 'Back to cancel', metrics: metrics),
                    ],
                  _Mode.lists => [
                      Text(
                        'Each change is saved to Ruh at once',
                        style: footnoteStyle,
                      ),
                      SizedBox(height: px(10)),
                      _BackLine(label: 'Back when done', metrics: metrics),
                    ],
                },
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The body's parts, top to bottom.
enum _PanelPart {
  art,
  eyebrow,
  title,
  details,
  note,
  play,
  watch,
  trailer,
  ruh,
  move,
  editor,
  notice,
  availability,
}

/// The buttons, top to bottom, as the layout stacks them.
const _buttonParts = [
  _PanelPart.play,
  _PanelPart.watch,
  _PanelPart.trailer,
  _PanelPart.ruh,
  _PanelPart.move,
];

/// Stacks the body's parts and gives way in order when the height runs out:
/// the art goes first (the hero behind the panel shows the same picture),
/// then the where-to-watch list is cut at the bottom. The JustWatch credit
/// sits in the footer under this layout, so a cut never takes it. The parts
/// are measured as laid out, not estimated, so the choice holds for any
/// title and any list. Rate and Lists take the buttons' place, under the
/// same top: the art stays as it was among the buttons ([keepArt]), and the
/// view gets the rest of the height (the lists scroll inside it).
class _PanelBodyLayout extends MultiChildLayoutDelegate {
  _PanelBodyLayout(this.metrics, {this.keepArt});

  final TvMetrics metrics;

  /// Null among the buttons; in Rate or Lists, whether the art shows.
  final bool? keepArt;

  static const _artHeight = 180.0;
  static const _artWidth = 320.0;

  /// Under the art, above the buttons, and between their rows. Rate and
  /// Lists added a third row, so these are tighter than the other gaps:
  /// with them the art still has its place over one or two groups of where
  /// to watch, measured on the TV.
  static const _artGap = 18.0;
  static const _buttonsGap = 24.0;
  static const _rowGap = 12.0;

  @override
  void performLayout(Size size) {
    final px = metrics.px;
    final loose = BoxConstraints(maxWidth: size.width);
    double heightOf(_PanelPart part) =>
        hasChild(part) ? layoutChild(part, loose).height : 0;
    double gapIf(_PanelPart part, double gap) => hasChild(part) ? gap : 0;

    // The parts whose height is what it is.
    final eyebrow = heightOf(_PanelPart.eyebrow);
    final title = heightOf(_PanelPart.title);
    final details = heightOf(_PanelPart.details);
    final note = heightOf(_PanelPart.note);
    final buttons = {for (final part in _buttonParts) part: heightOf(part)};
    final notice = heightOf(_PanelPart.notice);
    final top = eyebrow +
        px(22) +
        title +
        gapIf(_PanelPart.details, px(22)) +
        details +
        gapIf(_PanelPart.note, px(14)) +
        note;
    // Whichever buttons the panel has: the first under the top, the rest a
    // row gap apart.
    var buttonStack = 0.0;
    for (final part in _buttonParts.where(hasChild)) {
      buttonStack +=
          (buttonStack == 0 ? px(_buttonsGap) : px(_rowGap)) + buttons[part]!;
    }
    final noticeBlock = gapIf(_PanelPart.notice, px(14)) + notice;
    final artBlock = px(_artHeight) + px(_artGap);
    final listGap = gapIf(_PanelPart.availability, px(26));

    final bool showArt;
    var editor = 0.0;
    var list = 0.0;
    if (keepArt case final keep?) {
      showArt = keep;
      final above =
          top + (showArt ? artBlock : 0) + px(_buttonsGap) + noticeBlock;
      if (hasChild(_PanelPart.editor)) {
        editor = layoutChild(
          _PanelPart.editor,
          BoxConstraints(
            maxWidth: size.width,
            maxHeight: math.max(0.0, size.height - above),
          ),
        ).height;
      }
    } else {
      final fixed = top + buttonStack + noticeBlock;
      final room = math.max(0.0, size.height - fixed);
      // The list is laid out with the art's room as well as its own: a
      // short list leaves the art its place, and a long one is cut only
      // when even that much is not enough.
      if (hasChild(_PanelPart.availability)) {
        list = layoutChild(
          _PanelPart.availability,
          BoxConstraints(
            maxWidth: size.width,
            maxHeight: math.max(0.0, room - listGap),
          ),
        ).height;
      }
      showArt = listGap + list + artBlock <= room + 0.5;
    }
    final art = layoutChild(
      _PanelPart.art,
      BoxConstraints.tight(
        showArt ? Size(px(_artWidth), px(_artHeight)) : Size.zero,
      ),
    ).height;

    var y = 0.0;
    void place(_PanelPart part, double height, {double gap = 0}) {
      if (!hasChild(part)) return;
      y += gap;
      positionChild(part, Offset(0, y));
      y += height;
    }

    place(_PanelPart.art, art);
    place(_PanelPart.eyebrow, eyebrow, gap: showArt ? px(_artGap) : 0);
    place(_PanelPart.title, title, gap: px(22));
    place(_PanelPart.details, details, gap: px(22));
    place(_PanelPart.note, note, gap: px(14));
    var firstButton = true;
    for (final part in _buttonParts.where(hasChild)) {
      place(part, buttons[part]!,
          gap: firstButton ? px(_buttonsGap) : px(_rowGap));
      firstButton = false;
    }
    place(_PanelPart.editor, editor, gap: px(_buttonsGap));
    place(_PanelPart.notice, notice, gap: px(14));
    place(_PanelPart.availability, list, gap: listGap);
  }

  @override
  bool shouldRelayout(_PanelBodyLayout oldDelegate) =>
      oldDelegate.metrics.scale != metrics.scale ||
      oldDelegate.keepArt != keepArt;
}

/// Open, Trailer, Rate or Lists: a wide button with an icon, a label and
/// one line of what it does; ink when focused. Rate and Lists share a row,
/// so theirs is [compact].
class _PanelAction extends StatefulWidget {
  const _PanelAction({
    super.key,
    required this.icon,
    required this.label,
    required this.detail,
    required this.metrics,
    required this.focusNode,
    required this.onKeyEvent,
    required this.onPressed,
    this.autofocus = false,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final String detail;
  final TvMetrics metrics;
  final FocusNode focusNode;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;
  final VoidCallback onPressed;
  final bool autofocus;
  final bool compact;

  @override
  State<_PanelAction> createState() => _PanelActionState();
}

class _PanelActionState extends State<_PanelAction> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final px = widget.metrics.px;
    final foreground = _focused ? TvColors.onInk : TvColors.ink;
    final detailColor = _focused ? const Color(0xA80E1116) : TvColors.muted;
    return SizedBox(
      height: px(96),
      child: TvFocusSurface(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onKeyEvent: widget.onKeyEvent,
        onFocusChanged: (focused) => setState(() => _focused = focused),
        borderRadius: BorderRadius.circular(px(18)),
        focusScale: 1.02,
        focusRingWidth: 0,
        semanticLabel: widget.label,
        onPressed: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(
            horizontal: px(widget.compact ? 24 : 30),
          ),
          color: _focused ? TvColors.ink : const Color(0x12FFFFFF),
          child: Row(
            children: [
              Icon(widget.icon, size: px(34), color: foreground),
              SizedBox(width: px(widget.compact ? 16 : 22)),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tvText(
                        size: px(30),
                        weight: FontWeight.w700,
                        color: foreground,
                      ),
                    ),
                    SizedBox(height: px(4)),
                    Text(
                      widget.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tvText(
                        size: px(19),
                        weight: FontWeight.w500,
                        color: detailColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small uppercase heading over a group, as Where to watch has.
Widget _groupLabel(String text, TvMetrics metrics) => Text(
      text.toUpperCase(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: tvText(
        size: metrics.px(17),
        weight: FontWeight.w700,
        color: TvColors.faint,
        letterSpacing: metrics.px(2.4),
      ),
    );

/// Rate: 1 to 10 in a row, the chosen number filled with its Ruh score
/// colour as the app's badges have it (green from 8, yellow from 6, orange
/// from 4, red below), and what the remote does. While the score is being
/// saved the other numbers dim, as in the app.
class _Rater extends StatelessWidget {
  const _Rater({
    super.key,
    required this.score,
    required this.saving,
    required this.metrics,
  });

  final int score;
  final bool saving;
  final TvMetrics metrics;

  static Color colorFor(int score) => switch (score) {
        >= 8 => const Color(0xFF1EE87B),
        >= 6 => const Color(0xFFE8C81E),
        >= 4 => const Color(0xFFE88A1E),
        _ => const Color(0xFFE83A1E),
      };

  @override
  Widget build(BuildContext context) {
    final px = metrics.px;
    final hint =
        tvText(size: px(19), weight: FontWeight.w500, color: TvColors.muted);
    TextSpan keyName(String name) => TextSpan(
          text: name,
          style: tvText(size: px(19), weight: FontWeight.w700),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _groupLabel('Your rating', metrics),
        SizedBox(height: px(22)),
        Row(
          children: [
            for (var value = 1; value <= 10; value++) ...[
              if (value > 1) SizedBox(width: px(8)),
              Expanded(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: saving && value != score ? 0.5 : 1,
                  child: AnimatedContainer(
                    key: ValueKey('ruh-rate-$value'),
                    duration: const Duration(milliseconds: 120),
                    height: px(84),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: value == score ? colorFor(value) : TvColors.pill,
                      borderRadius: BorderRadius.circular(px(14)),
                      border: Border.all(
                        color: value == score
                            ? colorFor(value)
                            : const Color(0x1FFFFFFF),
                        width: px(2),
                      ),
                      boxShadow: [
                        if (value == score)
                          BoxShadow(color: TvColors.ink, spreadRadius: px(4)),
                      ],
                    ),
                    child: Text(
                      '$value',
                      style: tvText(
                        size: px(30),
                        weight: FontWeight.w700,
                        color: value == score ? TvColors.onInk : TvColors.ink,
                        tabularFigures: true,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        SizedBox(height: px(22)),
        Wrap(
          spacing: px(26),
          runSpacing: px(8),
          children: [
            Text.rich(
              TextSpan(children: [
                keyName('Left'),
                const TextSpan(text: ' and '),
                keyName('Right'),
                const TextSpan(text: ' to choose'),
              ]),
              style: hint,
            ),
            Text.rich(
              saving
                  ? const TextSpan(text: 'Saving')
                  : TextSpan(children: [
                      keyName('Select'),
                      const TextSpan(text: ' saves'),
                    ]),
              style: hint,
            ),
          ],
        ),
      ],
    );
  }
}

/// Lists: the account's lists that can hold the title. The ones that held
/// it when the view opened sit at the top under how many hold it now, the
/// others under Add to; a change never moves a row. The focused row is ink,
/// a list holding the title has a Ruh green check, and the view scrolls to
/// keep the focused row (and its heading) in sight.
class _ListsView extends StatelessWidget {
  const _ListsView({
    super.key,
    required this.state,
    required this.order,
    required this.heldAtOpen,
    required this.focusedIndex,
    required this.rowKeys,
    required this.heading,
    required this.metrics,
  });

  final RuhTitleState state;
  final List<String> order;
  final Set<String> heldAtOpen;
  final int focusedIndex;
  final Map<String, GlobalKey> rowKeys;
  final String heading;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final px = metrics.px;
    final byId = {for (final list in state.lists) list.listId: list};
    final rows = <Widget>[];
    var othersLabelled = false;
    for (var index = 0; index < order.length; index++) {
      final list = byId[order[index]];
      if (list == null) continue;
      final held = heldAtOpen.contains(list.listId);
      final label = switch (held) {
        true when index == 0 => heading,
        false when !othersLabelled => 'Add to',
        _ => null,
      };
      if (!held) othersLabelled = true;
      rows.add(
        Padding(
          // The heading travels with its first row, so scrolling to that
          // row shows it too.
          key: rowKeys.putIfAbsent(list.listId, GlobalKey.new),
          padding: EdgeInsets.only(
            top: index == 0 ? 0 : px(label == null ? 10 : 26),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (label != null) ...[
                _groupLabel(label, metrics),
                SizedBox(height: px(12)),
              ],
              _ListRow(
                list: list,
                focused: index == focusedIndex,
                metrics: metrics,
              ),
            ],
          ),
        ),
      );
    }
    return _EdgeFade(
      extent: px(_fadeExtent),
      child: SingleChildScrollView(
        // Focus moves the view; there is nothing to drag on a TV.
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    );
  }
}

/// How far the lists fade out at an edge with more to scroll.
const _fadeExtent = 36.0;

/// Fades the top or bottom edge of a scroll view while there is more that
/// way, so the cut row reads as more to come rather than a clipped one.
class _EdgeFade extends StatefulWidget {
  const _EdgeFade({required this.extent, required this.child});

  final double extent;
  final Widget child;

  @override
  State<_EdgeFade> createState() => _EdgeFadeState();
}

class _EdgeFadeState extends State<_EdgeFade> {
  bool _before = false;
  bool _after = false;

  bool _update(ScrollMetrics metrics) {
    final before = metrics.extentBefore > 0.5;
    final after = metrics.extentAfter > 0.5;
    if (before != _before || after != _after) {
      setState(() {
        _before = before;
        _after = after;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) => _update(notification.metrics),
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (notification) => _update(notification.metrics),
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) {
              final fade = rect.height <= 0
                  ? 0.0
                  : math.min(0.5, widget.extent / rect.height);
              return LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  _before ? Colors.transparent : Colors.black,
                  Colors.black,
                  Colors.black,
                  _after ? Colors.transparent : Colors.black,
                ],
                stops: [0, fade, 1 - fade, 1],
              ).createShader(rect);
            },
            child: widget.child,
          ),
        ),
      );
}

class _ListRow extends StatelessWidget {
  const _ListRow({
    required this.list,
    required this.focused,
    required this.metrics,
  });

  final RuhListChoice list;
  final bool focused;
  final TvMetrics metrics;

  String get _line {
    final count = list.items == 1 ? '1 title' : '${list.items} titles';
    return switch (list.view) {
      'ranked' => 'Ranked · $count',
      's_tier' => 'Tier · $count',
      _ => count,
    };
  }

  @override
  Widget build(BuildContext context) {
    final px = metrics.px;
    final on = list.hasTitle;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: px(78),
      padding: EdgeInsets.symmetric(horizontal: px(24)),
      decoration: BoxDecoration(
        color: focused ? TvColors.ink : TvColors.pill,
        borderRadius: BorderRadius.circular(px(16)),
      ),
      child: Row(
        children: [
          Container(
            width: px(34),
            height: px(34),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? TvColors.ruh : null,
              border: on
                  ? null
                  : Border.all(
                      color: focused ? const Color(0x800E1116) : TvColors.faint,
                      width: px(2),
                    ),
            ),
            child: on
                ? Icon(Icons.check_rounded, size: px(24), color: TvColors.onInk)
                : null,
          ),
          SizedBox(width: px(20)),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  list.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tvText(
                    size: px(26),
                    weight: FontWeight.w700,
                    color: focused ? TvColors.onInk : TvColors.ink,
                  ),
                ),
                SizedBox(height: px(2)),
                Text(
                  _line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tvText(
                    size: px(17),
                    weight: FontWeight.w500,
                    color: focused ? const Color(0x9E0E1116) : TvColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The remote's Back key and what it does here.
class _BackLine extends StatelessWidget {
  const _BackLine({required this.label, required this.metrics});

  final String label;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          _KeyGlyph(size: metrics.px(26)),
          SizedBox(width: metrics.px(12)),
          Text(
            label,
            style: tvText(
              size: metrics.px(19),
              weight: FontWeight.w600,
              color: TvColors.faint,
            ),
          ),
        ],
      );
}

/// Year and runtime or seasons, with a dot between.
class _DottedDetails extends StatelessWidget {
  const _DottedDetails({required this.details, required this.metrics});

  final List<String> details;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: metrics.px(14),
        children: [
          for (var index = 0; index < details.length; index++) ...[
            if (index > 0)
              SizedBox.square(
                dimension: metrics.px(5),
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: TvColors.faint,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            Text(
              details[index],
              style: tvText(
                size: metrics.px(24),
                weight: FontWeight.w500,
                color: TvColors.muted,
              ),
            ),
          ],
        ],
      );
}

/// Stream / Rent / Buy, only the groups that have an offer, as a
/// two-column list. Stream is every service whose price includes the title,
/// free or with ads included, each service once whatever its plan.
class _WhereToWatch extends StatelessWidget {
  const _WhereToWatch({required this.watch, required this.metrics});

  final WatchAvailability watch;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final px = metrics.px;
    final groups = <(String, List<String>)>[
      ('Stream', streamingServices(watch)),
      ('Rent', serviceNames(watch.rent)),
      ('Buy', serviceNames(watch.buy)),
    ].where((group) => group.$2.isNotEmpty).toList(growable: false);
    if (groups.isEmpty) {
      return Text(
        'No streaming availability listed',
        style: tvText(
          size: px(22),
          weight: FontWeight.w500,
          color: TvColors.muted,
        ),
      );
    }
    return Table(
      columnWidths: const {
        0: IntrinsicColumnWidth(),
        1: FlexColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        for (final (label, services) in groups)
          TableRow(
            children: [
              Padding(
                padding: EdgeInsets.only(right: px(28), bottom: px(12)),
                child: Text(
                  label,
                  style: tvText(
                    size: px(22),
                    weight: FontWeight.w600,
                    color: TvColors.faint,
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(bottom: px(12)),
                child: Text(
                  services.join(', '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tvText(size: px(22), weight: FontWeight.w600),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// The remote's Select key, as a ring with a dot.
class _KeyGlyph extends StatelessWidget {
  const _KeyGlyph({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: TvColors.faint, width: 2),
          ),
          child: Center(
            child: SizedBox.square(
              dimension: size * 8 / 26,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: TvColors.faint,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      );
}
