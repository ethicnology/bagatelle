import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:group/group.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:primitives/primitives.dart';

import 'bootstrap.dart';

final class BagatelleApp extends StatelessWidget {
  const BagatelleApp({
    super.key,
    this.dependencies,
    this.initialRoute,
    this.io,
  });

  final AppDependencies? dependencies;
  final String? initialRoute;
  final GroupIo? io;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Bagatelle',
    debugShowCheckedModeBanner: false,
    initialRoute: initialRoute,
    routes: {
      '/': (_) => _WorkspacePage(dependencies: dependencies, io: io),
      '/prototype': (_) => _WorkspacePage(demo: true, io: io),
    },
  );
}

final class _WorkspacePage extends StatefulWidget {
  const _WorkspacePage({this.dependencies, this.demo = false, this.io});
  final AppDependencies? dependencies;
  final bool demo;
  final GroupIo? io;

  @override
  State<_WorkspacePage> createState() => _WorkspacePageState();
}

final class _WorkspacePageState extends State<_WorkspacePage> {
  late final Future<({AppDependencies deps, GroupId? group})> _opening =
      _open();
  AppDependencies? _owned;

  Future<({AppDependencies deps, GroupId? group})> _open() async {
    final deps =
        widget.dependencies ?? await AppDependencies.open(demo: widget.demo);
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

  @override
  void dispose() {
    if (_owned case final deps?) unawaited(deps.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<({AppDependencies deps, GroupId? group})>(
        future: _opening,
        builder: (context, snapshot) {
          if (snapshot.data case final data?) {
            return GroupScreen(
              workspace: data.deps.workspace,
              initialGroup: data.group,
              consumeInitialFragment: data.deps.consumeInitialFragment,
              readOnly: data.deps.readOnly,
              io: widget.io,
              onPrototype: widget.demo
                  ? null
                  : () => unawaited(
                      Navigator.of(context).pushNamed<void>('/prototype'),
                    ),
            );
          }
          return ColoredBox(
            color: const Color(0xFF000000),
            child: Center(
              child: Text(
                snapshot.hasError
                    ? 'Impossible d’ouvrir l’espace Bagatelle.'
                    : 'Ouverture de Bagatelle…',
                style: const TextStyle(color: Color(0xFFEFECE4), fontSize: 16),
              ),
            ),
          );
        },
      );
}
