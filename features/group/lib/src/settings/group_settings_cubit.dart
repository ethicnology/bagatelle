import 'dart:typed_data';

import 'package:bloc/bloc.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';
import 'package:sync/sync.dart';

import '../workspace.dart';

final class GroupSettingsCubit extends Cubit<KitBrightness> {
  GroupSettingsCubit(this.workspace) : super(KitBrightness.oled);
  final GroupWorkspace workspace;

  void toggleTheme() => emit(
    state == KitBrightness.oled ? KitBrightness.paper : KitBrightness.oled,
  );

  Future<PublishResult> synchronize(GroupId group, List<Uri> relays) async {
    await workspace.configureRelays(group, relays);
    return workspace.synchronize(group, force: true);
  }

  Future<BagatelleBackupSnapshot> export(GroupId group) =>
      workspace.exportBackup(group);

  Future<void> markSaved(GroupId group, String frontier) =>
      workspace.noteBackup(group, frontier);

  Future<void> merge(GroupId group, Uint8List bytes) =>
      workspace.importBackup(group, bytes);
}
