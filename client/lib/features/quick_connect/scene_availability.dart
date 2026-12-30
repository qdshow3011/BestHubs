import 'dart:async';

import 'package:shtong/enum/enum.dart';
import 'package:shtong/features/xboard/state.dart';
import 'package:shtong/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'logic.dart';
import 'scenario.dart';
import 'scene_verify.dart';
import 'state.dart';

/// Per-node scene availability (v0.2.24): real through-node probes to
/// the scene's target domains, cached 30 minutes. A node with a
/// fresh failed verdict does not support that scene: the home list
/// hides it outright (v0.2.27, no greyed row) and the pick logic
/// rejects it again; a node never probed (core off, sweep pending)
/// is "unknown", never silently hidden. Sorting puts available
/// nodes first by probe delay, unknown next by node delay.
enum SceneAvailability { available, unavailable, unknown }

class SceneNodeVerdict {
  const SceneNodeVerdict({
    required this.availability,
    this.probeDelayMs,
    this.passedTargets = 0,
    this.totalTargets = 0,
    this.checkedAt,
    this.reason,
  });

  final SceneAvailability availability;

  /// Fastest passing target probe through this node; the sort key
  /// and the delay shown for available nodes.
  final int? probeDelayMs;
  final int passedTargets;
  final int totalTargets;
  final DateTime? checkedAt;

  /// Why unavailable, in plain language (region policy / probe).
  final String? reason;

  bool get fresh {
    if (checkedAt == null) return false;
    // A failed verdict hides the node, so it expires fast and the
    // next sweep re-probes; a pass may stand the full window.
    final window = availability == SceneAvailability.unavailable
        ? sceneAvailabilityUnavailableFreshFor
        : sceneAvailabilityFreshFor;
    return DateTime.now().difference(checkedAt!) < window;
  }
}

const sceneAvailabilityFreshFor = Duration(minutes: 30);
const sceneAvailabilityUnavailableFreshFor = Duration(minutes: 5);
const sceneAvailabilityConcurrency = 6;

/// Pure verdict from per-target probe delays (null = unreachable).
SceneNodeVerdict evaluateSceneVerdict({
  required List<int?> delays,
  required int minPass,
  DateTime? checkedAt,
}) {
  final passed = [
    for (final delay in delays)
      if (delay != null && delay >= 0) delay,
  ];
  final ok = passed.length >= minPass;
  return SceneNodeVerdict(
    availability: ok
        ? SceneAvailability.available
        : SceneAvailability.unavailable,
    probeDelayMs: passed.isEmpty
        ? null
        : passed.reduce((a, b) => a < b ? a : b),
    passedTargets: passed.length,
    totalTargets: delays.length,
    checkedAt: checkedAt ?? DateTime.now(),
    reason: ok ? null : 'probe',
  );
}

/// Region-policy verdict, decided without probing: AI应用 never
/// uses HK/MO/CN exits, other scenes never use CN exits.
SceneNodeVerdict? regionPolicyVerdict(
  CatalogNode node,
  OverseasScenario scenario,
) {
  // Only a real maintenance flag hides a node without probing. A
  // panel node whose subscription group has not loaded yet (core
  // off at cold start) is unknown, never "maintenance": hiding the
  // whole account list before connection hid every node (v0.2.25).
  if (node.maintenance) {
    return const SceneNodeVerdict(
      availability: SceneAvailability.unavailable,
      reason: 'maintenance',
    );
  }
  final code = regionCodeOfNode(node);
  if (scenario.canonical.isAi &&
      code != null &&
      aiExcludedRegionCodes.contains(code)) {
    return const SceneNodeVerdict(
      availability: SceneAvailability.unavailable,
      reason: 'region',
    );
  }
  if (!scenario.canonical.isAi && code == 'CN') {
    return const SceneNodeVerdict(
      availability: SceneAvailability.unavailable,
      reason: 'region',
    );
  }
  return null;
}

class SceneAvailabilityState {
  const SceneAvailabilityState({
    this.verdicts = const {},
    this.sweeping = false,
    this.targetsOverride,
  });

  /// scenario storageKey -> node name -> verdict
  final Map<String, Map<String, SceneNodeVerdict>> verdicts;
  final bool sweeping;
  final Map<OverseasScenario, SceneTargets>? targetsOverride;

  SceneNodeVerdict verdictFor(CatalogNode node, OverseasScenario scenario) {
    final policy = regionPolicyVerdict(node, scenario);
    if (policy != null) return policy;
    final verdict = verdicts[scenario.canonical.storageKey]?[node.name];
    if (verdict == null || !verdict.fresh) {
      return const SceneNodeVerdict(availability: SceneAvailability.unknown);
    }
    return verdict;
  }

  bool isKnownUnavailable(CatalogNode node, OverseasScenario scenario) =>
      verdictFor(node, scenario).availability == SceneAvailability.unavailable;
}

/// Scene node order: available by probe delay, unknown by node
/// delay, unavailable last. Stable within equal keys.
List<CatalogNode> sortNodesForScene(
  List<CatalogNode> nodes,
  OverseasScenario scenario,
  SceneAvailabilityState availability,
) {
  int rank(SceneAvailability value) => switch (value) {
    SceneAvailability.available => 0,
    SceneAvailability.unknown => 1,
    SceneAvailability.unavailable => 2,
  };
  final indexed = nodes.indexed.toList();
  indexed.sort((a, b) {
    final va = availability.verdictFor(a.$2, scenario);
    final vb = availability.verdictFor(b.$2, scenario);
    final byRank = rank(va.availability).compareTo(rank(vb.availability));
    if (byRank != 0) return byRank;
    // The measured node delay (connectivity test) is the sort key;
    // the scene probe delay only stands in before any measurement,
    // so re-testing every node re-orders the list by the fresh
    // delays, shortest first, failures last (v0.2.28).
    final da = a.$2.delayMs ?? va.probeDelayMs ?? 1 << 30;
    final db = b.$2.delayMs ?? vb.probeDelayMs ?? 1 << 30;
    final byDelay = (da < 0 ? 1 << 29 : da).compareTo(db < 0 ? 1 << 29 : db);
    if (byDelay != 0) return byDelay;
    return a.$1.compareTo(b.$1);
  });
  return [for (final entry in indexed) entry.$2];
}

/// Home list for [scenario] (v0.2.27): nodes known not to support
/// the scene are hidden, not greyed; the rest keep the scene delay
/// order (available by probe delay, then unknown by node delay).
/// Switching scene re-runs this against that scene's verdicts, so
/// its supporting nodes appear in delay order and the previous
/// scene's unsupported nodes drop out.
List<CatalogNode> visibleNodesForScene(
  List<CatalogNode> nodes,
  OverseasScenario scenario,
  SceneAvailabilityState availability,
) {
  return [
    for (final node in sortNodesForScene(nodes, scenario, availability))
      if (!availability.isKnownUnavailable(node, scenario)) node,
  ];
}

class SceneAvailabilityNotifier extends Notifier<SceneAvailabilityState> {
  var _generation = 0;
  OverseasScenario? _sweepingScenario;
  DateTime? _targetsFetchedAt;

  @override
  SceneAvailabilityState build() => const SceneAvailabilityState();

  void clear() {
    _generation++;
    _sweepingScenario = null;
    state = const SceneAvailabilityState();
  }

  List<CatalogNode> _catalog() {
    final delayMap = ref.read(delayDataSourceProvider);
    return buildNodeCatalog(
      groups: ref.read(groupsProvider),
      selectedMap: ref.read(selectedMapProvider),
      panelNodes: ref.read(xboardProvider).servers,
      delays: {for (final byName in delayMap.values) ...byName},
      marks: ref.read(proxyMarksProvider),
    );
  }

  /// Server-issued target list, refreshed at most hourly; any
  /// failure keeps the built-in list (same口径).
  Future<void> _refreshTargets() async {
    final fetchedAt = _targetsFetchedAt;
    if (fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < const Duration(hours: 1)) {
      return;
    }
    _targetsFetchedAt = DateTime.now();
    try {
      final override = await ref
          .read(xboardProvider.notifier)
          .fetchSceneTargets();
      if (override != null && ref.mounted) {
        state = SceneAvailabilityState(
          verdicts: state.verdicts,
          sweeping: state.sweeping,
          targetsOverride: override,
        );
      }
    } catch (_) {}
  }

  /// Probes every usable, policy-eligible node for [scenario]
  /// through its own exit. No-op while the core is not connected:
  /// probing a dead channel would grey out every node on a lie.
  /// Fresh verdicts are kept unless [force].
  Future<void> sweep(OverseasScenario scenario, {bool force = false}) async {
    final target = scenario.canonical;
    if (ref.read(coreStatusProvider) != CoreStatus.connected) return;
    // A scene switch supersedes a running sweep for another scene;
    // only a duplicate sweep for the same scene is a no-op.
    if (state.sweeping && _sweepingScenario == target && !force) return;
    final generation = ++_generation;
    await _refreshTargets();
    if (generation != _generation || !ref.mounted) return;
    final targets = sceneTargetsFor(target, overrides: state.targetsOverride);
    final existing = state.verdicts[target.storageKey] ?? const {};
    final candidates = [
      for (final node in _catalog())
        if (node.inSubscription &&
            regionPolicyVerdict(node, target) == null &&
            (force || !(existing[node.name]?.fresh ?? false)))
          node,
    ];
    if (candidates.isEmpty) return;
    _sweepingScenario = target;
    state = SceneAvailabilityState(
      verdicts: state.verdicts,
      sweeping: true,
      targetsOverride: state.targetsOverride,
    );
    final probe = ref.read(proxiesActionProvider.notifier).probeProxy;
    final results = <String, SceneNodeVerdict>{};
    var index = 0;
    Future<void> worker() async {
      while (index < candidates.length) {
        final node = candidates[index++];
        Future<List<int?>> probeAll(Duration timeout) => Future.wait([
          for (final url in targets.urls)
            probe(proxyName: node.name, testUrl: url, timeout: timeout)
                .timeout(timeout, onTimeout: () => null)
                .catchError((Object _) => null),
        ]);
        var verdict = evaluateSceneVerdict(
          delays: await probeAll(sceneVerifyTimeout),
          minPass: targets.minPass,
        );
        if (verdict.availability == SceneAvailability.unavailable) {
          // One slower retry before hiding the node: a single 3s
          // probe under sweep concurrency marked many healthy
          // general-scene nodes unavailable (v0.2.39).
          verdict = evaluateSceneVerdict(
            delays: await probeAll(const Duration(seconds: 6)),
            minPass: targets.minPass,
          );
        }
        results[node.name] = verdict;
        // Publish each verdict as it lands: waiting for all nodes
        // left the list unsorted and apparently stuck for minutes.
        if (ref.mounted && generation == _generation) {
          state = SceneAvailabilityState(
            verdicts: {
              ...state.verdicts,
              target.storageKey: {
                ...?state.verdicts[target.storageKey],
                node.name: verdict,
              },
            },
            sweeping: true,
            targetsOverride: state.targetsOverride,
          );
        }
      }
    }

    try {
      await Future.wait([
        for (var i = 0; i < sceneAvailabilityConcurrency; i++) worker(),
      ]);
    } finally {
      if (generation == _generation) _sweepingScenario = null;
      if (ref.mounted && generation == _generation) {
        state = SceneAvailabilityState(
          verdicts: {
            ...state.verdicts,
            target.storageKey: {...existing, ...results},
          },
          sweeping: false,
          targetsOverride: state.targetsOverride,
        );
      }
    }
  }
}

final sceneAvailabilityProvider =
    NotifierProvider<SceneAvailabilityNotifier, SceneAvailabilityState>(
      SceneAvailabilityNotifier.new,
    );
