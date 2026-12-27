import 'dart:async';
import 'dart:typed_data';

import 'package:bloc/bloc.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';
import 'package:sync/sync.dart';

import '../workspace.dart';

final class GroupSettingsState {
  const GroupSettingsState({
    this.brightness = KitBrightness.oled,
    this.bitcoinUnit = BitcoinUnit.sats,
  });

  final KitBrightness brightness;
  final BitcoinUnit bitcoinUnit;

  GroupSettingsState copyWith({
    KitBrightness? brightness,
    BitcoinUnit? bitcoinUnit,
  }) => GroupSettingsState(
    brightness: brightness ?? this.brightness,
    bitcoinUnit: bitcoinUnit ?? this.bitcoinUnit,
  );

  @override
  bool operator ==(Object other) =>
      other is GroupSettingsState &&
      other.brightness == brightness &&
      other.bitcoinUnit == bitcoinUnit;

  @override
  int get hashCode => Object.hash(brightness, bitcoinUnit);
}

final class GroupSettingsCubit extends Cubit<GroupSettingsState> {
  GroupSettingsCubit(this.workspace) : super(const GroupSettingsState());
  final GroupWorkspace workspace;

  Future<void> loadPreferences() async {
    final prefs = await workspace.readUiPreferences();
    if (isClosed) return;
    final brightness = prefs['brightness'] == KitBrightness.paper.name
        ? KitBrightness.paper
        : KitBrightness.oled;
    final bitcoinUnit = prefs['bitcoinUnit'] == BitcoinUnit.btc.name
        ? BitcoinUnit.btc
        : BitcoinUnit.sats;
    emit(GroupSettingsState(brightness: brightness, bitcoinUnit: bitcoinUnit));
  }

  void _persist(GroupSettingsState next) {
    unawaited(
      workspace.saveUiPreferences(
        brightness: next.brightness.name,
        bitcoinUnit: next.bitcoinUnit.name,
      ),
    );
  }

  void toggleTheme() {
    final next = state.copyWith(
      brightness: state.brightness == KitBrightness.oled
          ? KitBrightness.paper
          : KitBrightness.oled,
    );
    emit(next);
    _persist(next);
  }

  void toggleBitcoinUnit() => setBitcoinUnit(
    state.bitcoinUnit == BitcoinUnit.sats ? BitcoinUnit.btc : BitcoinUnit.sats,
  );

  void setBitcoinUnit(BitcoinUnit unit) {
    if (state.bitcoinUnit == unit) return;
    final next = state.copyWith(bitcoinUnit: unit);
    emit(next);
    _persist(next);
  }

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
