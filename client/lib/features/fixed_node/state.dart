import 'dart:async';

import 'package:shtong/common/preferences.dart';
import 'package:shtong/features/fixed_node/logic.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class FixedNodeNotifier extends Notifier<FixedNodeSetting> {
  var _loaded = false;
  var _touched = false;
  Future<void>? _loading;

  @override
  FixedNodeSetting build() {
    _loading = _load();
    unawaited(_loading);
    return const FixedNodeSetting();
  }

  Future<FixedNodeSetting> ensureLoaded() async {
    await _loading;
    return state;
  }

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    final stored = await Preferences().getFixedNodeSetting();
    if (!ref.mounted || _touched) return;
    state = FixedNodeSetting.decode(stored);
  }

  void _save(FixedNodeSetting next) {
    _touched = true;
    state = next;
    unawaited(Preferences().saveFixedNodeSetting(next.encode()));
  }

  void setEnabled(bool enabled) => _save(state.copyWith(enabled: enabled));

  void lockNode(String name) {
    if (name.isEmpty) return;
    _save(state.copyWith(nodeName: name, enabled: true));
  }

  /// The first pick locks itself in fixed mode; later picks only move
  /// the automatic traffic until the user re-locks by hand.
  void lockFirstPick(String name) {
    if (!state.enabled || state.nodeName != null || name.isEmpty) return;
    _save(state.copyWith(nodeName: name));
  }

  void addDomain(String domain) {
    if (state.domains.contains(domain)) return;
    _save(
      state.copyWith(
        customDomains: [...state.customDomains, domain],
        removedDomains: [
          for (final removed in state.removedDomains)
            if (removed != domain) removed,
        ],
      ),
    );
  }

  void removeDomain(String domain) {
    _save(
      state.copyWith(
        customDomains: [
          for (final custom in state.customDomains)
            if (custom != domain) custom,
        ],
        removedDomains: presetAccountDomains.contains(domain)
            ? [...state.removedDomains, domain]
            : state.removedDomains,
      ),
    );
  }
}

final fixedNodeProvider =
    NotifierProvider<FixedNodeNotifier, FixedNodeSetting>(
      FixedNodeNotifier.new,
    );
