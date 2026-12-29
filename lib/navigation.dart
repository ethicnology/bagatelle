import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:group/group.dart';
import 'package:kit/kit.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:primitives/primitives.dart';

import 'bootstrap.dart';
import 'src/invite_link.dart';
import 'src/route_native.dart'
    if (dart.library.js_interop) 'src/route_web.dart';

final class BagatelleApp extends StatefulWidget {
  const BagatelleApp({
    super.key,
    this.dependencies,
    this.initialRoute,
    this.io,
    this.openPersistent,
    this.initialLocale,
  });

  final AppDependencies? dependencies;
  final String? initialRoute;
  final GroupIo? io;
  final Future<AppDependencies> Function()? openPersistent;
  final Locale? initialLocale;

  @override
  State<BagatelleApp> createState() => _BagatelleAppState();
}

typedef _OpenWorkspace = ({AppDependencies deps, GroupId? group});

final class _BagatelleAppState extends State<BagatelleApp> {
  static const _supportedLocales = <Locale>[
    Locale('fr'),
    Locale('es'),
    Locale('ru'),
    Locale('uk'),
    Locale('hy'),
    Locale('en'),
  ];

  late final _startupInvite = inviteFragmentFromLink(
    widget.initialRoute ??
        WidgetsBinding.instance.platformDispatcher.defaultRouteName,
  );
  late final _locale = ValueNotifier<Locale?>(widget.initialLocale);
  Future<_OpenWorkspace>? _demoOpening;
  AppDependencies? _demo;

  void _setLocale(Locale? locale) {
    if (_locale.value != locale) {
      _locale.value = locale;
    }
  }

  Future<_OpenWorkspace> _openDemo() => _demoOpening ??= _prepareDemo();

  Future<_OpenWorkspace> _prepareDemo() async {
    final deps = await AppDependencies.open(demo: true);
    try {
      final group = await deps.workspace.seedLisbon();
      if (!mounted) throw StateError('App closed');
      _demo = deps;
      return (deps: deps, group: group);
    } on Object {
      _demoOpening = null;
      await deps.dispose();
      rethrow;
    }
  }

  @override
  void dispose() {
    _locale.dispose();
    if (_demo case final deps?) unawaited(deps.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Locale?>(
    valueListenable: _locale,
    builder: (context, locale, _) => MaterialApp(
      onGenerateTitle: (context) =>
          BagatelleLocalizations.of(context)?.appTitle ?? 'Bagatelle',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => KitSystemBars(child: child!),
      locale: locale,
      localizationsDelegates: BagatelleLocalizations.localizationsDelegates,
      supportedLocales: _supportedLocales,
      initialRoute: _startupInvite == null ? widget.initialRoute : '/',
      routes: {
        '/': (_) => _WorkspacePage(
          dependencies: widget.dependencies,
          io: widget.io,
          openPersistent: widget.openPersistent,
          startupInvite: _startupInvite,
          onLocaleChanged: _setLocale,
        ),
        '/prototype': (_) => _WorkspacePage(
          openDemo: _openDemo,
          io: widget.io,
          onLocaleChanged: _setLocale,
        ),
      },
    ),
  );
}

final class _WorkspacePage extends StatefulWidget {
  const _WorkspacePage({
    this.dependencies,
    this.openDemo,
    this.io,
    this.openPersistent,
    this.startupInvite,
    this.onLocaleChanged,
  });
  final AppDependencies? dependencies;
  final Future<_OpenWorkspace> Function()? openDemo;
  final GroupIo? io;
  final Future<AppDependencies> Function()? openPersistent;
  final String? startupInvite;
  final ValueChanged<Locale?>? onLocaleChanged;

  @override
  State<_WorkspacePage> createState() => _WorkspacePageState();
}

final class _WorkspacePageState extends State<_WorkspacePage>
    with WidgetsBindingObserver {
  late Future<_OpenWorkspace> _opening = widget.openDemo?.call() ?? _open();
  AppDependencies? _owned;
  String? Function()? _initialFragment;
  VoidCallback? _stopListening;
  VoidCallback? _stopNativeInvites;
  bool _released = false;
  bool _activating = false;
  String? _activationError;
  bool get _isDemo => widget.openDemo != null;
  late String? _incomingInvite = widget.startupInvite;
  int _invitationRevision = 0;

  @override
  void initState() {
    super.initState();
    if (!_isDemo) {
      WidgetsBinding.instance.addObserver(this);
      _stopNativeInvites = listenForNativeInvites(_receiveInvite);
    }
  }

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async {
    final fragment = inviteFragmentFromLink(routeInformation.uri.toString());
    if (fragment == null) return false;
    _receiveInvite(fragment);
    return true;
  }

  void _receiveInvite(String fragment) {
    setState(() {
      _incomingInvite = fragment;
      _invitationRevision++;
    });
  }

  String? _takeInvite(AppDependencies deps) {
    final fragment = _incomingInvite;
    _incomingInvite = null;
    final fallback = (_initialFragment ?? deps.consumeInitialFragment)();
    return fragment ?? fallback;
  }

  Future<_OpenWorkspace> _open({bool temporary = false}) async {
    final openPersistent = widget.openPersistent;
    final deps =
        widget.dependencies ??
        await (!temporary && openPersistent != null
            ? openPersistent()
            : AppDependencies.open(inMemory: temporary));
    if (widget.dependencies == null) {
      if (!mounted) {
        await deps.dispose();
        return (deps: deps, group: null);
      }
      _owned = deps;
      _initialFragment ??= deps.consumeInitialFragment;
      _watchWriter(deps);
    }
    return (deps: deps, group: null);
  }

  void _watchWriter(AppDependencies deps) {
    _stopListening?.call();
    _stopListening = deps.writerLock == WriterLockStatus.held
        ? listenForWriterHandoff(() {
            if (!mounted ||
                _released ||
                ModalRoute.of(context)?.isCurrent != true) {
              return;
            }
            _stopListening?.call();
            _stopListening = null;
            setState(() => _released = true);
            // Do not give up the lock until workspace and storage close has
            // drained their mutations; the requester only uses fresh stores.
            unawaited(deps.dispose());
          })
        : null;
  }

  Future<void> _activateTab() async {
    if (_activating) return;
    setState(() {
      _activating = true;
      _activationError = null;
    });
    try {
      final next = await AppDependencies.open(waitForWriter: true);
      if (!mounted || next.writerLock != WriterLockStatus.held) {
        await next.dispose();
        if (mounted) {
          final t = BagatelleLocalizations.of(context)!;
          setState(() {
            _activationError = t.closeOtherTabError;
          });
        }
        return;
      }
      final previous = _owned;
      _owned = next;
      _watchWriter(next);
      setState(() {
        _released = false;
        _opening = Future<_OpenWorkspace>.value((deps: next, group: null));
      });
      if (previous != null) await previous.dispose();
    } on Object {
      if (mounted) {
        final t = BagatelleLocalizations.of(context)!;
        setState(() => _activationError = t.tabActivationError);
      }
    } finally {
      if (mounted) setState(() => _activating = false);
    }
  }

  void _exitDemo() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      unawaited(navigator.pushReplacementNamed<void, void>('/'));
    }
  }

  @override
  void dispose() {
    if (!_isDemo) WidgetsBinding.instance.removeObserver(this);
    _stopListening?.call();
    _stopNativeInvites?.call();
    if (_owned case final deps?) unawaited(deps.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = BagatelleLocalizations.of(context)!;
    final page = FutureBuilder<_OpenWorkspace>(
      future: _opening,
      builder: (context, snapshot) {
        if (snapshot.data case final data?) {
          if (_released) {
            return _storageError(
              context,
              _activateTab,
              message: _activationError ?? t.readOnlyNotice,
              action: t.activateTab,
              busy: _activating,
            );
          }
          return GroupScreen(
            key: ObjectKey(data.deps),
            workspace: data.deps.workspace,
            initialGroup: data.group,
            consumeInitialFragment: () => _takeInvite(data.deps),
            invitationRevision: _invitationRevision,
            readOnly: data.deps.readOnly,
            onActivateTab: data.deps.readOnly ? _activateTab : null,
            activationError: _activationError,
            insecureBrowser: isInsecureBrowser,
            io: widget.io,
            onLocaleChanged: widget.onLocaleChanged,
            onExitPrototype: _isDemo ? _exitDemo : null,
            onPrototype: _isDemo
                ? null
                : () => unawaited(
                    Navigator.of(context).pushNamed<void>('/prototype'),
                  ),
          );
        }
        if (!_isDemo && snapshot.hasError) {
          return _storageError(
            context,
            () {
              final opening = _open(temporary: true);
              setState(() {
                _opening = opening;
              });
            },
            message: t.openWorkspaceError,
            action: t.continueTemporary,
          );
        }
        return ColoredBox(
          color: const Color(0xFF000000),
          child: Center(
            child: Semantics(
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isDemo && !snapshot.hasError)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: KitActivity(color: Color(0xFFEFECE4)),
                    ),
                  Text(
                    snapshot.hasError
                        ? t.openWorkspaceError
                        : _isDemo
                        ? t.preparingLisbonDemo
                        : t.openingApp,
                    style: const KitTypography(KitColors(KitBrightness.oled))
                        .body,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (!_isDemo) return page;
    return PopScope<void>(
      canPop: Navigator.of(context).canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && ModalRoute.of(context)?.isCurrent == true) _exitDemo();
      },
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _exitDemo},
        child: Focus(autofocus: true, child: page),
      ),
    );
  }
}

Widget _storageError(
  BuildContext context,
  FutureOr<void> Function() continueTemporarily, {
  required String message,
  required String action,
  bool busy = false,
}) => KitTheme(
  brightness: KitBrightness.oled,
  strings: KitStrings.forLocale(
    Localizations.maybeLocaleOf(context) ?? const Locale('fr'),
  ),
  child: Builder(
    builder: (context) {
      final theme = KitTheme.typeOf(context);
      return ColoredBox(
        color: theme.colors.field,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(message, style: theme.body, textAlign: TextAlign.center),
                  KitTextControl(
                    action,
                    primary: true,
                    busy: busy,
                    onTap: continueTemporarily,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  ),
);
