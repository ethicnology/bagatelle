import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:group/group.dart';
import 'package:kit/kit.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:primitives/primitives.dart';

import 'bootstrap.dart';
import 'src/route_native.dart'
    if (dart.library.js_interop) 'src/route_web.dart';

final class BagatelleApp extends StatelessWidget {
  const BagatelleApp({
    super.key,
    this.dependencies,
    this.initialRoute,
    this.io,
    this.openPersistent,
  });

  final AppDependencies? dependencies;
  final String? initialRoute;
  final GroupIo? io;
  final Future<AppDependencies> Function()? openPersistent;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Bagatelle',
    debugShowCheckedModeBanner: false,
    initialRoute: initialRoute,
    routes: {
      '/': (_) => _WorkspacePage(
        dependencies: dependencies,
        io: io,
        openPersistent: openPersistent,
      ),
      '/prototype': (_) => _WorkspacePage(demo: true, io: io),
    },
  );
}

final class _WorkspacePage extends StatefulWidget {
  const _WorkspacePage({
    this.dependencies,
    this.demo = false,
    this.io,
    this.openPersistent,
  });
  final AppDependencies? dependencies;
  final bool demo;
  final GroupIo? io;
  final Future<AppDependencies> Function()? openPersistent;

  @override
  State<_WorkspacePage> createState() => _WorkspacePageState();
}

final class _WorkspacePageState extends State<_WorkspacePage> {
  late Future<({AppDependencies deps, GroupId? group})> _opening = _open();
  AppDependencies? _owned;

  Future<({AppDependencies deps, GroupId? group})> _open({
    bool temporary = false,
  }) async {
    final openPersistent = widget.openPersistent;
    final deps =
        widget.dependencies ??
        await (!temporary && !widget.demo && openPersistent != null
            ? openPersistent()
            : AppDependencies.open(demo: widget.demo, inMemory: temporary));
    if (widget.dependencies == null) {
      if (!mounted) {
        await deps.dispose();
        return (deps: deps, group: null);
      }
      _owned = deps;
    }
    return (
      deps: deps,
      group: widget.demo ? await seedLisbon(deps.workspace) : null,
    );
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
    if (_owned case final deps?) unawaited(deps.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = FutureBuilder<({AppDependencies deps, GroupId? group})>(
      future: _opening,
      builder: (context, snapshot) {
        if (snapshot.data case final data?) {
          return GroupScreen(
            workspace: data.deps.workspace,
            initialGroup: data.group,
            consumeInitialFragment: data.deps.consumeInitialFragment,
            readOnly: data.deps.readOnly,
            insecureBrowser: isInsecureBrowser,
            io: widget.io,
            onExitPrototype: widget.demo ? _exitDemo : null,
            onPrototype: widget.demo
                ? null
                : () => unawaited(
                    Navigator.of(context).pushNamed<void>('/prototype'),
                  ),
          );
        }
        if (!widget.demo && snapshot.hasError) {
          return _storageError(() {
            final opening = _open(temporary: true);
            setState(() {
              _opening = opening;
            });
          });
        }
        return ColoredBox(
          color: const Color(0xFF000000),
          child: Center(
            child: Text(
              snapshot.hasError
                  ? 'Impossible d’ouvrir l’espace Bagatelle.'
                  : 'Ouverture de Bagatelle…',
              style: const KitTypography(KitColors(KitBrightness.oled)).body,
            ),
          ),
        );
      },
    );
    if (!widget.demo) return page;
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

Widget _storageError(VoidCallback continueTemporarily) => KitTheme(
  brightness: KitBrightness.oled,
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
                  Text(
                    'Impossible d’ouvrir l’espace Bagatelle.',
                    style: theme.body,
                    textAlign: TextAlign.center,
                  ),
                  KitTextControl(
                    'Continuer en session temporaire',
                    primary: true,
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
