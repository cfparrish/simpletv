/*
 * Simple TV - Phase 1 responsive TV shell.
 * Licensed under GPL-3.0-or-later.
 */

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import '../ruh/ruh_availability.dart';
import '../ruh/ruh_models.dart';
import 'chrome/first_look.dart';
import 'chrome/header_overlay.dart';
import 'chrome/home_background.dart';
import 'chrome/primary_navigation.dart';
import 'chrome/state_panel.dart';
import 'dialogs/diagnostics_dialog.dart';
import 'home_controller.dart';
import 'new_detail/hero_content.dart';
import 'new_detail/new_detail_experience.dart';
import 'new_detail/new_hero.dart';
import 'pages/apps_page.dart';
import 'pages/for_you_page.dart';
import 'pages/new_page.dart';
import 'remote_focus_controller.dart';
import 'ruh_panel.dart';
import 'settings_screen.dart';
import 'tv_design.dart';

export 'chrome/header_overlay.dart'
    show clockPanelKey, quickSettingsButtonKey, settingsButtonKey;
export 'chrome/primary_navigation.dart' show primaryNavigationKey;
export 'new_detail/new_hero.dart'
    show newDetailMediaFrameKey, newDetailStageKey;

/// The home screen: the three destinations over the scenic canvas, the
/// header, and the routes that open above them (Settings, the title panel,
/// the card menus). Data lives in [HomeController]; the remote's focus model
/// in [RemoteFocusController]; each destination's rows in its page.
class SimpleTvScreen extends StatefulWidget {
  const SimpleTvScreen({
    super.key,
    required this.dependencies,
    this.initialDestination = HomeDestination.forYou,
    this.fixedNow,
    this.warmUp = false,
  });

  final SimpleTvDependencies dependencies;
  final HomeDestination initialDestination;
  final DateTime? fixedNow;

  /// Whether the launcher starts the way the TV app does: the painting and
  /// the header first, then the rows all at once ([FirstLook]) when their
  /// pictures are in. Without it the rows show as they load.
  final bool warmUp;

  @override
  State<SimpleTvScreen> createState() => _SimpleTvScreenState();
}

class _SimpleTvScreenState extends State<SimpleTvScreen>
    with WidgetsBindingObserver
    implements RemoteFocusHost {
  late final HomeController _controller;
  late final RemoteFocusController _focus;
  late HomeDestination _destination;

  /// The New card the hero follows. The hero listens to it directly, so a
  /// move between cards redraws the hero alone; only the first card and
  /// the way back to none rebuild the screen, to move the shelves.
  final ValueNotifier<HeroSubject?> _hero = ValueNotifier(null);
  bool _heroShowing = false;

  /// A card on one of YouTube's rows has focus: New shows no hero and its
  /// rows start under the top bar.
  bool _rowsOnly = false;

  /// The destination the content was last laid out for: the content's top
  /// moves smoothly only within one destination.
  HomeDestination? _laidOutDestination;
  final GlobalKey<NewDetailExperienceState> _newExperienceKey = GlobalKey();
  bool _wasAway = false;
  StreamSubscription<String>? _homeIntentSubscription;

  /// The rows have come on after the launcher started ([FirstLook]).
  late bool _revealed = !widget.warmUp;
  bool _paintingShown = false;
  final Stopwatch _sincePainting = Stopwatch();
  bool _waitedLongEnough = false;
  Timer? _waitLimit;
  Timer? _settle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _focus = RemoteFocusController(this);
    _destination = widget.initialDestination;
    _controller = HomeController(widget.dependencies)
      ..setDestination(widget.initialDestination)
      ..addListener(_refresh);
    _homeIntentSubscription = widget.dependencies.homeIntents.listen(
      (event) {
        // Home pressed on the home screen, or the launcher opened from
        // outside, or back after the screen went off or the screensaver:
        // For You at the top. Coming back from something the launcher
        // started sends nothing, and the resume keeps the place.
        if (event == 'opened') unawaited(_controller.startSession());
        if (event == 'alreadyHome' || event == 'opened') {
          _returnToForYouTop();
        }
      },
      onError: (_) {
        // Without the platform's signal, Home simply resumes in place.
      },
    );
    unawaited(_controller.load());
    if (widget.warmUp) {
      _waitLimit = Timer(FirstLook.waitLimit, () {
        _waitedLongEnough = true;
        _revealWhenReady();
      });
    }
  }

  /// Brings the rows on once the painting shows and the first two rows have
  /// their pictures, or once they have waited [FirstLook.waitLimit]; at
  /// once when there are no rows to wait for (an error, nothing to show).
  void _revealWhenReady() {
    if (_revealed || _settle != null || !mounted) return;
    switch (_controller.state) {
      case LoadState.loading:
        return;
      case LoadState.error || LoadState.empty:
        setState(() => _revealed = true);
        return;
      case LoadState.ready:
        break;
    }
    final paintingReady = _paintingShown || _controller.background == null;
    if (!_waitedLongEnough && !(paintingReady && _controller.firstRowsReady)) {
      return;
    }
    // The painting finishes fading in first, and the last pictures to
    // arrive finish decoding.
    var wait = FirstLook.settle;
    if (_paintingShown) {
      final fading = HomeBackground.fadeIn - _sincePainting.elapsed;
      if (fading > wait) wait = fading;
    }
    _settle = Timer(_waitedLongEnough ? Duration.zero : wait, () {
      if (mounted) setState(() => _revealed = true);
    });
  }

  void _paintingOnScreen() {
    if (_paintingShown) return;
    _paintingShown = true;
    _sincePainting.start();
    _revealWhenReady();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {});
    _revealWhenReady();
    // The card the hero follows may have gone with this refresh (its list
    // removed, the account unlinked): the hero goes too and the shelves
    // take its room now, not at the next card focus.
    if (_hero.value case final subject?
        when resolveHeroContent(subject, _controller) == null) {
      _setHero(null);
    }
    // Cards for rows or items that just disappeared unmount in this frame;
    // their focus nodes are released once that has happened.
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.pruneRowNodes());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _wasAway) {
      _wasAway = false;
      unawaited(_resumeInPlace());
      return;
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _wasAway = true;
      _controller.suspendRefreshes();
    }
  }

  /// Back from another app (Back, or Home pressed there): the destination,
  /// row and card the viewer left are still in place, so only the key holds
  /// are cleared and the provider rows refresh. A focused card that the
  /// refresh removes is handled by the focus controller's recovery.
  Future<void> _resumeInPlace() async {
    _newExperienceKey.currentState?.exitFullScreen();
    _focus.cancelHolds();
    await _controller.resumeRefreshes();
  }

  /// Home pressed while the launcher is already in front, or the launcher
  /// opened from outside or after the screen went off: For You, at the top,
  /// with the destination focused, whatever was open.
  void _returnToForYouTop() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    const destination = HomeDestination.forYou;
    _newExperienceKey.currentState?.exitFullScreen();
    _focus.cancelHolds();
    _focus.navigationMode = true;
    _focus.activeRowKey = null;
    _focus.anchoredRows[destination] = null;
    _hero.value = null;
    setState(() {
      _destination = destination;
      _heroShowing = false;
      _rowsOnly = false;
    });
    _controller.setDestination(destination);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = _focus.pageScrollController(destination);
      if (controller.hasClients && controller.offset != 0) {
        controller.jumpTo(0);
      }
      _focus.navigationNode(destination).requestFocus();
    });
  }

  @override
  void dispose() {
    _waitLimit?.cancel();
    _settle?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_homeIntentSubscription?.cancel());
    _focus.dispose();
    _hero.dispose();
    _controller
      ..removeListener(_refresh)
      ..dispose();
    super.dispose();
  }

  void _handleBack() {
    if (_newExperienceKey.currentState?.exitFullScreen() == true) return;
    if (_destination != HomeDestination.forYou) {
      setState(() => _destination = HomeDestination.forYou);
      _controller.setDestination(HomeDestination.forYou);
    }
  }

  // RemoteFocusHost

  @override
  HomeDestination get destination => _destination;

  @override
  bool get isHomeRouteCurrent => ModalRoute.of(context)?.isCurrent != false;

  @override
  List<FocusRowSpec> rowsFor(HomeDestination destination) =>
      switch (destination) {
        HomeDestination.forYou => ForYouPage.rows(_controller),
        HomeDestination.newArrivals => NewPage.rows(_controller),
        HomeDestination.apps => AppsPage.rows(_controller),
      };

  @override
  void selectDestination(HomeDestination destination) {
    _focus.navigationMode = true;
    _focus.activeRowKey = null;
    if (_destination == destination) {
      if (destination == HomeDestination.newArrivals) _setHero(null);
      return;
    }
    _newExperienceKey.currentState?.exitFullScreen();
    _hero.value = null;
    setState(() {
      _destination = destination;
      _heroShowing = false;
      _rowsOnly = false;
      _focus.anchoredRows[destination] = null;
    });
    _controller.setDestination(destination);
  }

  @override
  bool exitFullScreen() =>
      _newExperienceKey.currentState?.exitFullScreen() == true;

  @override
  void clearNewSelection() => _setHero(null);

  /// A New card took focus (or the top bar took it back): the hero follows.
  void _setHero(HeroSubject? subject) {
    _hero.value = subject;
    final showing = subject != null;
    if (showing != _heroShowing || _rowsOnly) {
      setState(() {
        _heroShowing = showing;
        _rowsOnly = false;
      });
    }
  }

  /// A card on one of YouTube's rows took focus: the hero steps aside and
  /// the rows move up under the top bar, as on Google TV.
  void _showRowsOnly() {
    _hero.value = null;
    if (!_rowsOnly || _heroShowing) {
      setState(() {
        _heroShowing = false;
        _rowsOnly = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
        },
        child: Actions(
          actions: {
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) {
                _handleBack();
                return null;
              },
            ),
          },
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, result) {
              if (!didPop) _handleBack();
            },
            child: Scaffold(
              backgroundColor: Colors.black,
              body: LayoutBuilder(
                builder: (context, constraints) {
                  final metrics = TvMetrics.fromAvailable(
                    Size(constraints.maxWidth, constraints.maxHeight),
                  );
                  return ColoredBox(
                    color: Colors.black,
                    child: Center(
                      child: SizedBox(
                        width: metrics.canvasSize.width,
                        height: metrics.canvasSize.height,
                        child: _buildCanvas(metrics),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );

  Widget _buildCanvas(TvMetrics metrics) {
    final glide = _laidOutDestination == _destination;
    _laidOutDestination = _destination;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Starting up, the screen stays dark until the painting fades in.
        if (widget.warmUp && _controller.state == LoadState.loading)
          const ColoredBox(color: Colors.black)
        else
          HomeBackground(
            selection: _controller.background,
            metrics: metrics,
            onShown: widget.warmUp && !_paintingShown ? _paintingOnScreen : null,
          ),
        const ReadabilityScrim(),
        // The hero lies under the top bar, the shelves and the header: its
        // billboard and scrims cover the painting, not the page.
        if (_destination == HomeDestination.newArrivals && _heroShowing)
          NewDetailExperience(
            key: _newExperienceKey,
            selection: _hero,
            controller: _controller,
            metrics: metrics,
            previewsEnabled: _controller.settings.motionPreviewsEnabled,
          ),
        PrimaryNavigation(
          destination: _destination,
          metrics: metrics,
          onSelected: selectDestination,
          nodeFor: _focus.navigationNode,
          onKeyEvent: _focus.handleNavigationKey,
        ),
        AnimatedPositioned(
          // Within New the rows glide between their place under the hero
          // and their place under the top bar; a change of destination
          // moves them at once, under the page's own cross-fade.
          duration: glide ? const Duration(milliseconds: 220) : Duration.zero,
          curve: Curves.easeOutCubic,
          left: metrics.safeX,
          right: metrics.safeX,
          // The shelves start at the first title's design position: 506 on
          // For You, 618 under New's hero (NewHero.shelfTop plus the page's
          // focus padding), 190 on New while a YouTube row has focus, and
          // the Apps grid at 190.
          top: metrics.px(_contentTop),
          bottom: 0,
          child: _buildContent(metrics),
        ),
        HeaderOverlay(
          metrics: metrics,
          fixedNow: widget.fixedNow,
          onSettings: _showSettings,
          settingsFocusNode: _focus.settingsNode,
          onSettingsKeyEvent: _focus.handleSettingsKey,
          onSettingsFocusChanged: _focus.handleSettingsFocus,
          onQuickSettings: () => _launch(
            'TV settings',
            widget.dependencies.systemServices.openQuickSettings,
          ),
          quickSettingsFocusNode: _focus.quickSettingsNode,
          onQuickSettingsKeyEvent: _focus.handleQuickSettingsKey,
        ),
      ],
    );
  }

  double get _contentTop => switch (_destination) {
        HomeDestination.forYou => ForYouPage.contentTop,
        HomeDestination.apps => 178,
        HomeDestination.newArrivals when _heroShowing => NewHero.shelfTop,
        HomeDestination.newArrivals when _rowsOnly => NewPage.rowsOnlyTop,
        _ => 544,
      };

  Widget _buildContent(TvMetrics metrics) {
    switch (_controller.state) {
      // Starting up, nothing shows under the header until the rows come on.
      case LoadState.loading when widget.warmUp:
        return const SizedBox.shrink();
      case LoadState.loading:
        return StatePanel(
          key: const Key('loading-state'),
          metrics: metrics,
          icon: Icons.hourglass_top_rounded,
          title: 'Getting the room ready',
          message: 'Loading local launcher data…',
        );
      case LoadState.error:
        return StatePanel(
          key: const Key('error-state'),
          metrics: metrics,
          icon: Icons.warning_amber_rounded,
          title: 'Could not load local data',
          message: 'Nothing was sent off this television.',
          actionLabel: 'Try again',
          onAction: _controller.load,
        );
      case LoadState.empty:
        return StatePanel(
          key: const Key('empty-state'),
          metrics: metrics,
          icon: Icons.weekend_outlined,
          title: 'Your home is ready',
          message: 'Local content from your selected apps will appear here.',
        );
      case LoadState.ready:
        break;
    }

    final pages = AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      // A page shorter than its slot (the Apps grid) stays at the top; the
      // switcher's default stack would centre it.
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topLeft,
        children: [...previous, if (current != null) current],
      ),
      child: switch (_destination) {
        HomeDestination.forYou => ForYouPage(
            controller: _controller,
            focus: _focus,
            metrics: metrics,
            onLaunch: _launch,
            onContinueActions: _showContinueActions,
            onHistoryActions: _showHistoryActions,
            onRuhTitle: _showRuhPanel,
          ),
        HomeDestination.newArrivals => _buildNew(metrics),
        HomeDestination.apps => _buildApps(metrics),
      },
    );
    return widget.warmUp ? FirstLook(revealed: _revealed, child: pages) : pages;
  }

  Widget _buildNew(TvMetrics metrics) {
    final hasRuhShelves =
        _controller.newCatalogShelves.any((shelf) => shelf.items.isNotEmpty);
    if (_controller.arrivalChannels.isEmpty && !hasRuhShelves) {
      return StatePanel(
        key: const Key('new-empty-state'),
        metrics: metrics,
        icon: Icons.auto_awesome_outlined,
        title: 'No recommendations from your apps yet',
        message:
            'Recommendations published by your selected apps will appear here.',
      );
    }
    return NewPage(
      controller: _controller,
      focus: _focus,
      metrics: metrics,
      onLaunch: _launch,
      onFocusSubject: _setHero,
      onRowsOnly: _showRowsOnly,
      onRuhTitle: _showRuhPanel,
    );
  }

  Widget _buildApps(TvMetrics metrics) {
    if (_controller.apps.isEmpty) {
      return StatePanel(
        key: const Key('apps-empty-state'),
        metrics: metrics,
        icon: Icons.apps_rounded,
        title: 'No apps chosen',
        message: 'Choose the apps to show here in Settings, under Apps.',
      );
    }
    return AppsPage(
      controller: _controller,
      focus: _focus,
      metrics: metrics,
      onLaunch: _launch,
    );
  }

  void _launch(String title, Future<bool> Function() action) {
    // The app about to open takes the screen and the speakers; a preview
    // still counting down on New must not start under it.
    _newExperienceKey.currentState?.suspendPreview();
    unawaited(_completeLaunch(title, action));
  }

  Future<void> _completeLaunch(
    String title,
    Future<bool> Function() action,
  ) async {
    final launched = await action();
    if (!mounted || launched) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text('Could not open $title on this television.'),
        ),
      );
  }

  Future<void> _showDiagnostics() => showDialog<void>(
        context: context,
        builder: (context) => DiagnosticsDialog(
          snapshot: _controller.loadDiagnostics(),
          ruh: widget.dependencies.ruhShelves?.diagnostics,
          ruhLoadError: _controller.ruhLoadError,
        ),
      );

  Future<void> _showSettings() async {
    // Settings covers the page; a preview playing under it would be heard.
    _newExperienceKey.currentState?.suspendPreview();
    final route = settingsRoute(
      SettingsScreen(
        ruh: widget.dependencies.ruhShelves,
        systemServices: widget.dependencies.systemServices,
        onShowDiagnostics: _showDiagnostics,
        appChoice: widget.dependencies.appChoice,
        onAppsChanged: _controller.appsChosen,
        background: _controller.background,
        backgroundPictures: widget.dependencies.background,
        backgroundSource: _controller.backgroundSource,
        onBackgroundSourceChanged: _controller.setBackgroundSource,
        fixedNow: widget.fixedNow,
      ),
      name: 'settings',
    );
    await Navigator.of(context).push(route);
    // Once the closing transition is over the route has handed focus back
    // (or had nothing left to hand it to).
    await route.completed;
    _focus.recoverLostFocus();
  }

  Future<void> _showRuhPanel(CatalogTitle title, CatalogShelf shelf) async {
    _newExperienceKey.currentState?.suspendPreview();
    final rowKey = _focus.activeRowKey;
    final app = watchApp(title.watch, _controller.installedApps);
    await showRuhTitlePanel(
      context,
      title: title,
      shelfTitle: shelf.title,
      fromRuh: shelf.kind != CatalogShelfKind.trending,
      services: widget.dependencies.systemServices,
      openApp: app == null
          ? null
          : PanelOpenApp(
              name: app.label,
              onOpen: () => _controller.launchApp(app),
            ),
      actions: _controller.ruhTitleActions,
      onChanged: _controller.refreshRuhAfterChange,
    );
    _focus.restoreRowFocus(rowKey, title.entryId);
  }

  /// Holding a Continue Watching card (Select plays it): the title panel,
  /// with Rate and Lists when the title is on Ruh, and the one move, to
  /// Finished or moved on.
  Future<void> _showContinueActions(ContinueWatchingItem item) =>
      _showWatchedPanel(
        shelfTitle: 'Continue watching',
        itemId: item.id,
        name: item.title,
        artwork: item.artwork,
        contentType: item.contentType,
        moves: [
          PanelMove(
            icon: Icons.check_circle_outline_rounded,
            label: 'Move to Finished',
            detail: 'Clears it from Continue Watching',
            onMove: () => _controller.moveToFinished(item),
          ),
        ],
      );

  /// Select on a Finished or moved on card: the title panel, with Play
  /// (the app's own link, where it stopped), Rate and Lists when the title
  /// is on Ruh, and two moves: back to Continue Watching, or off the row.
  Future<void> _showHistoryActions(CompletedItem item) => _showWatchedPanel(
        shelfTitle: 'Finished or moved on',
        itemId: item.id,
        name: item.title,
        artwork: item.artwork,
        contentType: item.contentType,
        play: PanelPlay(
          detail: switch (episodeLabel(
            seasonNumber: item.seasonNumber,
            episodeNumber: item.episodeNumber,
            episodeTitle: item.episodeTitle,
          )) {
            final episode? => 'Opens $episode in ${item.providerName}',
            null => 'Opens it in ${item.providerName}',
          },
          onPlay: () => _controller.playFinished(item),
        ),
        moves: [
          PanelMove(
            icon: Icons.undo_rounded,
            label: 'Move back',
            detail: 'Puts it back in Continue Watching',
            onMove: () => _controller.moveBackToContinue(item),
          ),
          PanelMove(
            icon: Icons.delete_outline_rounded,
            label: 'Remove',
            detail: 'Clears it from this row',
            onMove: () => _controller.removeFromFinished(item),
          ),
        ],
      );

  /// The panel for a card an app published: no Watch or Trailer (the card
  /// plays itself), Rate and Lists for the show or movie when the TV can
  /// tell which Ruh title it is, and a note saying what they act on or how
  /// to get them.
  Future<void> _showWatchedPanel({
    required String shelfTitle,
    required String itemId,
    required String name,
    required ArtworkReference artwork,
    required ProgramContentType contentType,
    PanelPlay? play,
    List<PanelMove> moves = const [],
  }) async {
    final rowKey = _focus.activeRowKey;
    final match = _controller.ruhTitleFor(name, contentType);
    final linked = _controller.ruhTitleActions != null;
    final known =
        match == null ? null : _controller.ruhCatalogTitle(match.entryId);
    final part = contentType == ProgramContentType.tvEpisode ||
        contentType == ProgramContentType.tvSeason;
    await showRuhTitlePanel(
      context,
      title: CatalogTitle(
        entryId: match?.entryId ?? itemId,
        title: match?.title ?? name,
        kind: match?.kind ?? CatalogTitleKind.unknown,
        year: match?.year,
        runtime: known?.runtime,
        seasonCount: known?.seasonCount,
        artwork: artwork,
      ),
      services: widget.dependencies.systemServices,
      shelfTitle: shelfTitle,
      fromRuh: match != null,
      actions: match == null ? null : _controller.ruhTitleActions,
      onChanged: _controller.refreshRuhAfterChange,
      offerWatch: false,
      note: match != null
          ? (part ? 'Rate and Lists act on the show, not the episode.' : null)
          : linked
              ? 'Not in your Ruh lists. Add it to a list on your phone, '
                  'and Rate and Lists will show up here.'
              : null,
      play: play,
      moves: moves,
    );
    _focus.restoreRowFocus(rowKey, itemId);
  }
}
