/* Simple TV - GPL-3.0-or-later */

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/models.dart';
import '../domain/repositories.dart';
import '../ruh/ruh_format.dart';
import '../ruh/ruh_link_controller.dart';
import '../ruh/ruh_shelves_repository.dart';
import 'chrome/header_overlay.dart';
import 'chrome/home_background.dart';
import 'settings_apps.dart';
import 'settings_background.dart';
import 'tv_design.dart';
import 'widgets/compact_shelf.dart';
import 'widgets/tv_action_button.dart';
import 'widgets/tv_focus_surface.dart';

const settingsScreenKey = Key('settings-screen');
const ruhAccountPageKey = Key('ruh-account-page');
const ruhLinkPageKey = Key('ruh-link-page');
const ruhLinkCodeKey = Key('ruh-link-code');
const ruhConnectButtonKey = Key('ruh-connect-button');
const ruhDisconnectButtonKey = Key('ruh-disconnect-button');
const ruhConfirmDisconnectButtonKey = Key('ruh-confirm-disconnect-button');
const ruhKeepButtonKey = Key('ruh-keep-button');
const ruhLinkDoneButtonKey = Key('ruh-link-done-button');
const aboutPageKey = Key('about-page');

Key settingsRowKey(String id) => Key('settings-row-$id');

const tmdbNotice =
    'This product uses the TMDB API but is not endorsed or certified by TMDB.';
const justWatchCredit = 'Streaming availability from JustWatch';
const copyrightNotice = 'Copyright (C) 2026 the Simple TV contributors. '
    'This program comes with ABSOLUTELY NO WARRANTY.';
const licenseNotice = 'Free software under the GNU GPL v3 or later. '
    'Source code: github.com/cfparrish/simpletv';
const tmdbLogoAsset = 'assets/simple_tv/credits/tmdb-primary-short-blue.png';
// The typeface credit, under the TYPEFACE heading: the font's name, the
// copyright line from its OFL header and its licence. The font file and
// licence text ship under assets/fonts/.
const figtreeCredit = 'Figtree. Copyright 2022 The Figtree Project '
    'Authors (https://github.com/erikdkennedy/figtree). '
    'SIL Open Font License 1.1.';

/// A full page above the home screen. Back pops it, and the focus the page
/// below had (the Settings glyph, a row) comes back with it. The transition
/// route is returned so a caller can await `completed`, the end of the
/// closing transition.
PageRouteBuilder<void> settingsRoute(Widget page, {required String name}) =>
    PageRouteBuilder<void>(
      settings: RouteSettings(name: name),
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(opacity: animation, child: child),
    );

enum _Section { ruh, apps, background, diagnostics, tvSettings, about }

/// Settings: a list on the left (Ruh account
/// only when the build is configured for it, Apps, Background,
/// Diagnostics, TV settings, About and credits) and the focused
/// row's content on the right. Up and Down
/// move between rows; Right, or Select on the Ruh row, moves into a body
/// button; Left comes back; Back returns to the list, and from the list
/// closes Settings. Linking happens in the body: Connect shows the code and
/// the steps, Back cancels, Done after approval returns to the account.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.ruh,
    required this.systemServices,
    required this.onShowDiagnostics,
    this.appChoice,
    this.onAppsChanged,
    this.background,
    this.backgroundPictures,
    this.backgroundSource = BackgroundSource.pictures,
    this.onBackgroundSourceChanged,
    this.fixedNow,
  });

  final RuhShelvesRepository? ruh;
  final SystemServices systemServices;
  final Future<void> Function() onShowDiagnostics;

  /// The home screen's apps; null leaves the Apps row out.
  final AppChoiceRepository? appChoice;

  /// The home screen re-reads its apps after a change here.
  final Future<void> Function()? onAppsChanged;

  /// The home screen's background, kept behind the heavy scrim.
  final BackgroundSelection? background;

  /// The pictures the background takes turns with, for the Background
  /// page; null, or no [onBackgroundSourceChanged], leaves the page out.
  final BackgroundRepository? backgroundPictures;

  /// What the background shows when Settings opens.
  final BackgroundSource backgroundSource;

  /// The viewer chose what the background shows.
  final Future<void> Function(BackgroundSource source)?
      onBackgroundSourceChanged;
  final DateTime? fixedNow;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late _Section _section = _sections.first;
  final Map<_Section, FocusNode> _navNodes = {};
  final GlobalKey<AppsSettingsBodyState> _appsKey = GlobalKey();
  final GlobalKey<BackgroundSettingsBodyState> _backgroundKey = GlobalKey();

  /// What the background shows, as chosen while Settings is open.
  late BackgroundSource _backgroundSource = widget.backgroundSource;

  /// The body's main button: Connect, Disconnect (and its confirm), Done.
  final FocusNode _bodyNode = FocusNode(debugLabel: 'settings-body');
  final FocusNode _keepNode = FocusNode(debugLabel: 'settings-keep');
  bool _linking = false;
  bool _confirmingDisconnect = false;
  bool _disconnecting = false;

  List<_Section> get _sections => [
        if (widget.ruh != null) _Section.ruh,
        if (widget.appChoice != null) _Section.apps,
        if (widget.backgroundPictures != null &&
            widget.onBackgroundSourceChanged != null)
          _Section.background,
        _Section.diagnostics,
        _Section.tvSettings,
        _Section.about,
      ];

  FocusNode _navNode(_Section section) => _navNodes.putIfAbsent(
        section,
        () => FocusNode(debugLabel: 'settings-row-${section.name}'),
      );

  @override
  void dispose() {
    for (final node in _navNodes.values) {
      node.dispose();
    }
    _bodyNode.dispose();
    _keepNode.dispose();
    super.dispose();
  }

  /// Whether the body of the current section has a button to move into.
  bool get _bodyHasButton => _section == _Section.ruh && !_linking;

  void _focusBody() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _bodyNode.requestFocus();
      });

  void _focusNav() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _navNode(_section).requestFocus();
      });

  void _showSection(_Section section) {
    if (_section == section) return;
    setState(() {
      _section = section;
      _confirmingDisconnect = false;
    });
  }

  /// Keys on a row of the list.
  KeyEventResult _navKey(_Section section, FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final sections = _sections;
    final index = sections.indexOf(section);
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
        if (index > 0) _navNode(sections[index - 1]).requestFocus();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowDown:
        if (index < sections.length - 1) {
          _navNode(sections[index + 1]).requestFocus();
        }
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
        if (section == _Section.apps) {
          _appsKey.currentState?.focusFirst();
        } else if (section == _Section.background) {
          _backgroundKey.currentState?.focusFirst();
        } else if (_bodyHasButton) {
          _bodyNode.requestFocus();
        }
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Select on a row.
  void _select(_Section section) {
    switch (section) {
      case _Section.ruh:
        if (_bodyHasButton) _bodyNode.requestFocus();
      case _Section.apps:
        _appsKey.currentState?.focusFirst();
      case _Section.background:
        _backgroundKey.currentState?.focusFirst();
      case _Section.diagnostics:
        unawaited(widget.onShowDiagnostics());
      case _Section.tvSettings:
        unawaited(_openTvSettings());
      case _Section.about:
        break;
    }
  }

  /// Keys on the body's main button: Left returns to the list.
  KeyEventResult _bodyKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _navNode(_section).requestFocus();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
        if (_confirmingDisconnect) _keepNode.requestFocus();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowDown:
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _keepKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _bodyNode.requestFocus();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight ||
            LogicalKeyboardKey.arrowUp ||
            LogicalKeyboardKey.arrowDown:
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _openTvSettings() async {
    final opened = await widget.systemServices.openSystemSettings();
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 2),
          content: Text('Settings are not available on this TV'),
        ),
      );
  }

  void _startLinking() {
    setState(() => _linking = true);
  }

  void _finishLinking() {
    setState(() => _linking = false);
    _focusBody();
  }

  Future<void> _disconnect() async {
    final ruh = widget.ruh;
    if (ruh == null || _disconnecting) return;
    setState(() => _disconnecting = true);
    await ruh.disconnect();
    if (!mounted) return;
    setState(() {
      _disconnecting = false;
      _confirmingDisconnect = false;
    });
  }

  /// Back: a link in progress is cancelled; a confirm is kept; focus in
  /// the body returns to the list; from the list Settings closes.
  void _handleBack() {
    if (_appsKey.currentState?.dropIfMoving() ?? false) return;
    if (_linking) {
      setState(() => _linking = false);
      _focusNav();
      return;
    }
    if (_confirmingDisconnect) {
      setState(() => _confirmingDisconnect = false);
      _focusBody();
      return;
    }
    final primary = FocusManager.instance.primaryFocus;
    final inBody =
        primary != null && primary is! FocusScopeNode && !_isNav(primary);
    if (inBody) {
      _navNode(_section).requestFocus();
      return;
    }
    Navigator.of(context).pop();
  }

  bool _isNav(FocusNode node) => _navNodes.values.contains(node);

  @override
  Widget build(BuildContext context) {
    final metrics = TvMetrics.fromAvailable(MediaQuery.sizeOf(context));
    final px = metrics.px;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: TvColors.base,
        body: Center(
          child: SizedBox(
            key: settingsScreenKey,
            width: metrics.canvasSize.width,
            height: metrics.canvasSize.height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                HomeBackground(selection: widget.background, metrics: metrics),
                const ColoredBox(color: Color(0xDB07090D)),
                ClockPanel(metrics: metrics, fixedNow: widget.fixedNow),
                SettingsGlyphSlot(
                  metrics: metrics,
                  child: SettingsGlyph(metrics: metrics, active: true),
                ),
                Positioned(
                  left: px(96),
                  top: px(168),
                  width: px(470),
                  child: _buildNav(metrics),
                ),
                Positioned(
                  left: px(680),
                  top: px(168),
                  right: px(120),
                  bottom: px(60),
                  child: _buildBody(metrics),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNav(TvMetrics metrics) {
    final sections = _sections;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Settings',
          style: tvText(
            size: metrics.px(52),
            weight: FontWeight.w800,
            letterSpacing: metrics.px(-1.04),
          ),
        ),
        SizedBox(height: metrics.px(26)),
        for (final section in sections)
          Padding(
            padding: EdgeInsets.only(bottom: metrics.px(10)),
            child: _NavRow(
              key: settingsRowKey(_rowId(section)),
              section: section,
              metrics: metrics,
              focusNode: _navNode(section),
              autofocus: section == sections.first,
              current: _section == section,
              onFocused: () => _showSection(section),
              onKeyEvent: (node, event) => _navKey(section, node, event),
              onPressed: () => _select(section),
            ),
          ),
      ],
    );
  }

  static String _rowId(_Section section) => switch (section) {
        _Section.ruh => 'ruh',
        _Section.apps => 'apps',
        _Section.background => 'background',
        _Section.diagnostics => 'diagnostics',
        _Section.tvSettings => 'tv-settings',
        _Section.about => 'about',
      };

  Widget _buildBody(TvMetrics metrics) {
    // The Apps page scrolls its own lists, so it takes the body's height.
    if (_section == _Section.apps) {
      return AppsSettingsBody(
        key: _appsKey,
        repository: widget.appChoice!,
        metrics: metrics,
        onLeave: () => _navNode(_Section.apps).requestFocus(),
        onChanged: widget.onAppsChanged,
      );
    }
    final body = switch (_section) {
      _Section.apps => const SizedBox.shrink(),
      _Section.background => BackgroundSettingsBody(
          key: _backgroundKey,
          pictures: widget.backgroundPictures!,
          source: _backgroundSource,
          metrics: metrics,
          onLeave: () => _navNode(_Section.background).requestFocus(),
          onChanged: (source) {
            _backgroundSource = source;
            return widget.onBackgroundSourceChanged!(source);
          },
        ),
      _Section.ruh => _linking
          ? RuhLinkBody(
              key: ruhLinkPageKey,
              repository: widget.ruh!,
              metrics: metrics,
              onDone: _finishLinking,
            )
          : ListenableBuilder(
              listenable: widget.ruh!,
              builder: (context, _) => _RuhAccountBody(
                key: ruhAccountPageKey,
                repository: widget.ruh!,
                metrics: metrics,
                buttonNode: _bodyNode,
                keepNode: _keepNode,
                confirming: _confirmingDisconnect,
                onButtonKey: _bodyKey,
                onKeepKey: _keepKey,
                onConnect: _startLinking,
                onDisconnect: () {
                  setState(() => _confirmingDisconnect = true);
                  _focusBody();
                },
                onConfirmDisconnect: () => unawaited(_disconnect()),
                onKeep: () {
                  setState(() => _confirmingDisconnect = false);
                  _focusBody();
                },
              ),
            ),
      _Section.diagnostics => const _InfoBody(
          title: 'Diagnostics',
          lede: 'What this TV publishes, read-only: Watch Next, the '
              'recommendation channels, the apps Android lists, and the Ruh '
              'connection.',
          note: 'Select to open',
        ),
      _Section.tvSettings => const _InfoBody(
          title: 'TV settings',
          lede: "Opens this television's own settings.",
          note: 'Select to open',
        ),
      _Section.about => AboutBody(
          key: aboutPageKey,
          systemServices: widget.systemServices,
          ruhConfigured: widget.ruh != null,
        ),
    };
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: body,
    );
  }
}

class _NavRow extends StatefulWidget {
  const _NavRow({
    super.key,
    required this.section,
    required this.metrics,
    required this.focusNode,
    required this.autofocus,
    required this.current,
    required this.onFocused,
    required this.onKeyEvent,
    required this.onPressed,
  });

  final _Section section;
  final TvMetrics metrics;
  final FocusNode focusNode;
  final bool autofocus;
  final bool current;
  final VoidCallback onFocused;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;
  final VoidCallback onPressed;

  @override
  State<_NavRow> createState() => _NavRowState();
}

class _NavRowState extends State<_NavRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final px = widget.metrics.px;
    final label = switch (widget.section) {
      _Section.ruh => 'Ruh account',
      _Section.apps => 'Apps',
      _Section.background => 'Background',
      _Section.diagnostics => 'Diagnostics',
      _Section.tvSettings => 'TV settings',
      _Section.about => 'About and credits',
    };
    final foreground = _focused
        ? TvColors.onInk
        : widget.current
            ? TvColors.ink
            : TvColors.muted;
    final fill = _focused
        ? TvColors.ink
        : widget.current
            ? TvColors.glassCurrent
            : Colors.transparent;
    final Widget icon = switch (widget.section) {
      _Section.ruh => RuhDot(size: px(12)),
      _Section.apps =>
        Icon(Icons.apps_rounded, size: px(26), color: foreground),
      _Section.background =>
        Icon(Icons.wallpaper_rounded, size: px(26), color: foreground),
      _Section.diagnostics =>
        Icon(Icons.bar_chart_rounded, size: px(26), color: foreground),
      _Section.tvSettings =>
        Icon(Icons.tv_rounded, size: px(26), color: foreground),
      _Section.about =>
        Icon(Icons.info_outline_rounded, size: px(26), color: foreground),
    };
    return SizedBox(
      height: px(74),
      child: TvFocusSurface(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        borderRadius: BorderRadius.circular(px(16)),
        focusScale: 1,
        focusRingWidth: 0,
        restingBorder: false,
        semanticLabel: label,
        onFocusChanged: (focused) {
          setState(() => _focused = focused);
          if (focused) widget.onFocused();
        },
        onKeyEvent: widget.onKeyEvent,
        onPressed: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          color: fill,
          padding: EdgeInsets.symmetric(horizontal: px(26)),
          child: Row(
            children: [
              SizedBox(width: px(26), child: Center(child: icon)),
              SizedBox(width: px(18)),
              Expanded(
                child: Text(
                  label,
                  style: tvText(
                    size: px(26),
                    weight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
              ),
              if (widget.section == _Section.tvSettings)
                Icon(
                  Icons.open_in_new_rounded,
                  size: px(20),
                  color: foreground.withOpacity(0.6),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A body with nothing to do but say what Select does.
class _InfoBody extends StatelessWidget {
  const _InfoBody({
    required this.title,
    required this.lede,
    required this.note,
  });

  final String title;
  final String lede;
  final String note;

  @override
  Widget build(BuildContext context) {
    final metrics = TvMetrics.fromAvailable(MediaQuery.sizeOf(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BodyTitle(title, metrics),
        SizedBox(height: metrics.px(26)),
        _Lede(lede, metrics),
        SizedBox(height: metrics.px(26)),
        _Note(note, metrics),
      ],
    );
  }
}

/// The Ruh connection: not connected and Connect, or the name, Connected,
/// the last fetch and Disconnect with its inline confirm.
class _RuhAccountBody extends StatelessWidget {
  const _RuhAccountBody({
    super.key,
    required this.repository,
    required this.metrics,
    required this.buttonNode,
    required this.keepNode,
    required this.confirming,
    required this.onButtonKey,
    required this.onKeepKey,
    required this.onConnect,
    required this.onDisconnect,
    required this.onConfirmDisconnect,
    required this.onKeep,
  });

  final RuhShelvesRepository repository;
  final TvMetrics metrics;
  final FocusNode buttonNode;
  final FocusNode keepNode;
  final bool confirming;
  final KeyEventResult Function(FocusNode, KeyEvent) onButtonKey;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeepKey;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;
  final VoidCallback onConfirmDisconnect;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context) {
    final px = metrics.px;
    if (!repository.isLinked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BodyTitle('Ruh account', metrics),
          SizedBox(height: px(26)),
          _Lede(
            'Connect this TV to a Ruh account and the lists you choose on '
            'your phone appear first on New.',
            metrics,
          ),
          SizedBox(height: px(26)),
          Text(
            'Not connected',
            style: tvText(size: px(22), weight: FontWeight.w600),
          ),
          SizedBox(height: px(18)),
          TvActionButton(
            key: ruhConnectButtonKey,
            label: 'Connect',
            metrics: metrics,
            focusNode: buttonNode,
            onKeyEvent: onButtonKey,
            onPressed: onConnect,
          ),
          SizedBox(height: px(26)),
          _Note(
            'This TV shows the lists you pick. It also receives the names of '
            'your other lists and the titles in them, and can rate titles and '
            'add or remove them from your lists. You can disconnect it anytime '
            'in Ruh.',
            metrics,
          ),
        ],
      );
    }
    final lastFetch = repository.lastFetchAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BodyTitle('Ruh account', metrics),
        SizedBox(height: px(26)),
        Text(
          repository.tvName ?? 'TV',
          style: tvText(size: px(32), weight: FontWeight.w700),
        ),
        SizedBox(height: px(8)),
        Text(
          'Connected',
          style: tvText(
            size: px(22),
            weight: FontWeight.w600,
            color: TvColors.accent,
          ),
        ),
        SizedBox(height: px(8)),
        Text(
          lastFetch == null
              ? 'Lists not fetched yet'
              : 'Lists updated ${formatDateTime(lastFetch)}',
          style: tvText(
            size: px(22),
            weight: FontWeight.w500,
            color: TvColors.muted,
          ),
        ),
        SizedBox(height: px(28)),
        if (confirming)
          Row(
            children: [
              Text(
                'Disconnect this TV?',
                style: tvText(size: px(22), weight: FontWeight.w500),
              ),
              SizedBox(width: px(18)),
              TvActionButton(
                key: ruhConfirmDisconnectButtonKey,
                label: 'Disconnect',
                metrics: metrics,
                focusNode: buttonNode,
                onKeyEvent: onButtonKey,
                onPressed: onConfirmDisconnect,
              ),
              SizedBox(width: px(14)),
              TvActionButton(
                key: ruhKeepButtonKey,
                label: 'Keep',
                metrics: metrics,
                focusNode: keepNode,
                onKeyEvent: onKeepKey,
                onPressed: onKeep,
              ),
            ],
          )
        else
          TvActionButton(
            key: ruhDisconnectButtonKey,
            label: 'Disconnect',
            metrics: metrics,
            focusNode: buttonNode,
            onKeyEvent: onButtonKey,
            onPressed: onDisconnect,
          ),
        SizedBox(height: px(26)),
        _Note(
          'Disconnecting forgets the link and the lists kept on this TV. '
          'Nothing changes on your phone.',
          metrics,
        ),
      ],
    );
  }
}

/// The link flow in the body: a code to enter on the phone, polled until
/// approved. Nothing is polled or minted while the launcher is not in
/// front; the flow continues where it stopped once it is back.
class RuhLinkBody extends StatefulWidget {
  const RuhLinkBody({
    super.key,
    required this.repository,
    required this.metrics,
    required this.onDone,
  });

  final RuhShelvesRepository repository;
  final TvMetrics metrics;

  /// Done after approval: the account body takes over.
  final VoidCallback onDone;

  @override
  State<RuhLinkBody> createState() => _RuhLinkBodyState();
}

class _RuhLinkBodyState extends State<RuhLinkBody> with WidgetsBindingObserver {
  late final RuhLinkController _controller;

  /// Holds focus while the body has no button, so the list behind does not
  /// take the remote; arrows do nothing here and Back cancels.
  final FocusNode _holder = FocusNode(debugLabel: 'ruh-link');
  final FocusNode _button = FocusNode(debugLabel: 'ruh-link-button');
  Timer? _ticker;
  DateTime? _codeShownAt;
  Duration _codeLifetime = Duration.zero;
  RuhLinkPhase? _focusedPhase;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = widget.repository.startLink()..addListener(_handleChange);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _controller.phase == RuhLinkPhase.waitingForApproval) {
        setState(() {});
      }
    });
    _placeFocus();
    unawaited(_controller.start());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _controller.resume();
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _controller.suspend();
    }
  }

  void _handleChange() {
    if (!mounted) return;
    if (_controller.phase == RuhLinkPhase.waitingForApproval &&
        _focusedPhase != RuhLinkPhase.waitingForApproval) {
      _codeShownAt = DateTime.now();
      _codeLifetime = _controller.remaining;
    }
    setState(() {});
    _placeFocus();
  }

  bool get _hasButton =>
      _controller.phase == RuhLinkPhase.failed ||
      _controller.phase == RuhLinkPhase.approved;

  void _placeFocus() {
    final phase = _controller.phase;
    if (_focusedPhase == phase) return;
    _focusedPhase = phase;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      (_hasButton ? _button : _holder).requestFocus();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _controller
      ..removeListener(_handleChange)
      ..dispose();
    _holder.dispose();
    _button.dispose();
    super.dispose();
  }

  /// `9:41`, counting down from the code's lifetime.
  String get _expiresIn {
    final shownAt = _codeShownAt;
    var remaining = _codeLifetime;
    if (shownAt != null) remaining -= DateTime.now().difference(shownAt);
    if (remaining.isNegative) remaining = Duration.zero;
    final minutes = remaining.inMinutes;
    final seconds =
        remaining.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  KeyEventResult _swallowArrows(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final isArrow = key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight;
    return isArrow ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    final px = metrics.px;
    final phase = _controller.phase;
    return Focus(
      focusNode: _holder,
      canRequestFocus: !_hasButton,
      skipTraversal: true,
      onKeyEvent: _swallowArrows,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BodyTitle(
            phase == RuhLinkPhase.approved ? 'Connected' : 'Connect Ruh',
            metrics,
          ),
          SizedBox(height: px(26)),
          ...switch (phase) {
            RuhLinkPhase.requesting => [
                _Lede(
                    'Your Ruh lists become the first shelves on New.', metrics),
                SizedBox(height: px(26)),
                _CodeCard(
                  metrics: metrics,
                  status: const _Status(pulse: true, text: 'Getting a code…'),
                ),
              ],
            RuhLinkPhase.waitingForApproval => [
                _Lede(
                    'Your Ruh lists become the first shelves on New.', metrics),
                SizedBox(height: px(26)),
                _CodeCard(
                  metrics: metrics,
                  code: _controller.userCode ?? '',
                  status: _Status(
                    pulse: true,
                    text: _controller.unreachable
                        ? 'Waiting for your phone, trying to reach Ruh'
                        : 'Waiting for your phone',
                    detail: 'Code expires in $_expiresIn',
                  ),
                ),
                SizedBox(height: px(26)),
                _Steps(metrics: metrics),
                SizedBox(height: px(26)),
                _Note(
                  'This TV shows the lists you pick. It also receives the '
                  'names of your other lists and the titles in them, and can '
                  'rate titles and add or remove them from your lists. You can '
                  'disconnect it anytime in Ruh.',
                  metrics,
                ),
                SizedBox(height: px(14)),
                _Note('Back to cancel', metrics),
              ],
            RuhLinkPhase.throttled => [
                Text(
                  'Too many attempts for now',
                  style: tvText(size: px(26), weight: FontWeight.w700),
                ),
                SizedBox(height: px(10)),
                _Lede(
                  'A new code is requested automatically in '
                  '${_wait(_controller.retryAfter)}.',
                  metrics,
                ),
                SizedBox(height: px(26)),
                _Note('Back to cancel', metrics),
              ],
            RuhLinkPhase.failed => [
                Text(
                  'Could not connect',
                  style: tvText(size: px(26), weight: FontWeight.w700),
                ),
                SizedBox(height: px(10)),
                _Lede(
                  "Check this TV's internet connection, then try again.",
                  metrics,
                ),
                SizedBox(height: px(26)),
                TvActionButton(
                  label: 'Try again',
                  metrics: metrics,
                  focusNode: _button,
                  onKeyEvent: _swallowArrows,
                  onPressed: () => unawaited(_controller.start()),
                ),
                SizedBox(height: px(26)),
                _Note('Back to cancel', metrics),
              ],
            RuhLinkPhase.approved => [
                Text(
                  _controller.tvName ?? 'TV',
                  style: tvText(size: px(32), weight: FontWeight.w700),
                ),
                SizedBox(height: px(8)),
                Text(
                  'Connected',
                  style: tvText(
                    size: px(22),
                    weight: FontWeight.w600,
                    color: TvColors.accent,
                  ),
                ),
                SizedBox(height: px(10)),
                _Lede('Your lists are on their way to New.', metrics),
                SizedBox(height: px(26)),
                TvActionButton(
                  key: ruhLinkDoneButtonKey,
                  label: 'Done',
                  metrics: metrics,
                  focusNode: _button,
                  onKeyEvent: _swallowArrows,
                  onPressed: widget.onDone,
                ),
                SizedBox(height: px(26)),
                _Note('Back to return', metrics),
              ],
          },
        ],
      ),
    );
  }

  static String _wait(Duration duration) {
    if (duration < const Duration(minutes: 1)) return 'a moment';
    final minutes = (duration.inSeconds / 60).ceil();
    return minutes == 1 ? 'a minute' : '$minutes minutes';
  }
}

class _Status {
  const _Status({required this.pulse, required this.text, this.detail});

  final bool pulse;
  final String text;
  final String? detail;
}

/// The code to type into the phone, large, with its status under it.
class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.metrics, required this.status, this.code});

  final TvMetrics metrics;
  final _Status status;
  final String? code;

  @override
  Widget build(BuildContext context) {
    final px = metrics.px;
    final code = this.code;
    final dash = code == null ? -1 : code.indexOf('-');
    return Container(
      width: px(860),
      padding: EdgeInsets.fromLTRB(px(48), px(40), px(48), px(40)),
      decoration: BoxDecoration(
        color: const Color(0x0FFFFFFF),
        border: Border.all(color: TvColors.hairline),
        borderRadius: BorderRadius.circular(px(22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (code != null) ...[
            Text.rich(
              dash < 0
                  ? TextSpan(text: code)
                  : TextSpan(
                      text: code.substring(0, dash),
                      children: [
                        TextSpan(
                          text: code.substring(dash, dash + 1),
                          style: const TextStyle(color: TvColors.faint),
                        ),
                        TextSpan(text: code.substring(dash + 1)),
                      ],
                    ),
              key: ruhLinkCodeKey,
              style: tvText(
                size: px(124),
                weight: FontWeight.w700,
                height: 1,
                letterSpacing: px(7.4),
                tabularFigures: true,
              ),
            ),
            SizedBox(height: px(18)),
          ],
          // A Wrap, not a Row: the line is long and must survive a wide font.
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: px(14),
            runSpacing: px(8),
            children: [
              if (status.pulse) _Pulse(size: px(12)),
              Text(
                status.text,
                style: tvText(
                  size: px(22),
                  weight: FontWeight.w600,
                  color: TvColors.muted,
                ),
              ),
              if (status.detail case final detail?) ...[
                SizedBox.square(
                  dimension: px(5),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: TvColors.faint,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Text(
                  detail,
                  style: tvText(
                    size: px(22),
                    weight: FontWeight.w600,
                    color: TvColors.muted,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// A green dot that breathes while the television waits.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.size});

  final double size;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = Curves.easeOut.transform(_controller.value);
          return SizedBox.square(
            dimension: widget.size,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: TvColors.ruh,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: TvColors.ruh.withOpacity(0.55 * (1 - t)),
                    spreadRadius: widget.size * 1.2 * t,
                  ),
                ],
              ),
            ),
          );
        },
      );
}

/// The three numbered steps.
class _Steps extends StatelessWidget {
  const _Steps({required this.metrics});

  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final px = metrics.px;
    final plain = tvText(size: px(25), color: TvColors.muted);
    final bold = tvText(size: px(25), weight: FontWeight.w600);
    final steps = <List<InlineSpan>>[
      [
        TextSpan(text: 'Open Ruh', style: bold),
        const TextSpan(text: ' on your phone')
      ],
      [
        const TextSpan(text: 'Go to '),
        TextSpan(text: 'Me', style: bold),
        const TextSpan(text: ', open the menu, then '),
        TextSpan(text: 'TV', style: bold),
      ],
      [
        const TextSpan(text: 'Choose '),
        TextSpan(text: 'Connect a TV', style: bold),
        const TextSpan(text: ' and enter the code'),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < steps.length; index++)
          Padding(
            padding: EdgeInsets.only(bottom: px(14)),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: px(40),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      color: Color(0x1AFFFFFF),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '${index + 1}',
                        style: tvText(size: px(19), weight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: px(18)),
                Flexible(
                  child: Text.rich(
                    TextSpan(style: plain, children: steps[index]),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// App name and version, the data credits and the licence, in two
/// columns.
class AboutBody extends StatefulWidget {
  const AboutBody({
    super.key,
    required this.systemServices,
    required this.ruhConfigured,
  });

  final SystemServices systemServices;

  /// Whether this build carries the Ruh shelves, and so their credit.
  final bool ruhConfigured;

  @override
  State<AboutBody> createState() => _AboutBodyState();
}

class _AboutBodyState extends State<AboutBody> {
  late final Future<String?> _version = widget.systemServices.appVersion();

  @override
  Widget build(BuildContext context) {
    final metrics = TvMetrics.fromAvailable(MediaQuery.sizeOf(context));
    final px = metrics.px;
    Widget section(String heading, List<Widget> lines) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              heading,
              style: tvText(
                size: px(16),
                weight: FontWeight.w700,
                color: TvColors.faint,
                letterSpacing: px(2.56),
              ),
            ),
            SizedBox(height: px(10)),
            for (final line in lines)
              Padding(
                padding: EdgeInsets.only(bottom: px(8)),
                child: line,
              ),
          ],
        );
    Widget credit(String text, {Color color = TvColors.muted}) => Text(
          text,
          style: tvText(size: px(22), height: 1.45, color: color),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BodyTitle('About and credits', metrics),
        SizedBox(height: px(26)),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  section('SIMPLE TV', [
                    FutureBuilder<String?>(
                      future: _version,
                      builder: (context, snapshot) => credit(
                        snapshot.data == null
                            ? 'Simple TV'
                            : 'Simple TV ${snapshot.data}',
                        color: TvColors.ink,
                      ),
                    ),
                    credit('A private, local-first Android TV launcher.'),
                    // The notice GPLv3 section 5(d) asks an interactive
                    // program to show.
                    credit(copyrightNotice),
                    credit(licenseNotice),
                    credit(
                      'Based on FLauncher by Étienne Fesser and LTvLauncher by '
                      'LeanBitLab',
                    ),
                  ]),
                  SizedBox(height: px(34)),
                  section('STREAMING AVAILABILITY', [credit(justWatchCredit)]),
                  SizedBox(height: px(34)),
                  section('TYPEFACE', [credit(figtreeCredit)]),
                ],
              ),
            ),
            SizedBox(width: px(56)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  section('MOVIE AND TV DATA', [
                    Image.asset(
                      tmdbLogoAsset,
                      height: px(40),
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                    credit(tmdbNotice),
                  ]),
                  if (widget.ruhConfigured) ...[
                    SizedBox(height: px(34)),
                    section('YOUR LISTS', [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(top: px(11)),
                            child: RuhDot(size: px(9)),
                          ),
                          SizedBox(width: px(10)),
                          Expanded(
                            child: credit(
                              'Shelves marked Ruh come from your Ruh account.',
                            ),
                          ),
                        ],
                      ),
                    ]),
                  ],
                  SizedBox(height: px(34)),
                  section('BACKGROUND', [
                    credit(
                      'Albert Bierstadt and J. M. W. Turner, public domain',
                    ),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BodyTitle extends StatelessWidget {
  const _BodyTitle(this.text, this.metrics);

  final String text;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: tvText(
          size: metrics.px(56),
          weight: FontWeight.w800,
          height: 1.05,
          letterSpacing: metrics.px(-1.12),
        ),
      );
}

class _Lede extends StatelessWidget {
  const _Lede(this.text, this.metrics);

  final String text;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: tvText(
          size: metrics.px(26),
          height: 1.4,
          color: TvColors.muted,
        ),
      );
}

class _Note extends StatelessWidget {
  const _Note(this.text, this.metrics);

  final String text;
  final TvMetrics metrics;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: tvText(
          size: metrics.px(20),
          height: 1.4,
          color: TvColors.faint,
        ),
      );
}
