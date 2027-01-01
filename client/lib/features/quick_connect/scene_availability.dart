import 'dart:async';
import 'dart:convert';

import 'package:shtong/common/common.dart';
import 'package:shtong/enum/enum.dart';
import 'package:shtong/features/xboard/state.dart';
import 'package:shtong/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'logic.dart';
import 'scenario.dart';
import 'scene_verify.dart';
import 'state.dart';

/// Per-node scene availability: real through-node probes to the
/// scene's target domains. Available verdicts cache 2 hours,
/// unavailable 30 minutes, both persisted so a cold start lists
/// from the last verdicts and probes behind it (v0.2.42). A node
/// with a fresh failed verdict does not support that scene: the
/// home list hides it outright and the pick logic rejects it
/// again; a node never probed is "unknown", never silently
/// hidden. Sorting puts available nodes first by probe delay,
/// unknown next by node delay; while a sweep runs the visible
/// order is frozen and verdicts only update row state, so the
/// list never jumps under the user's finger.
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
    final window = availability == SceneAvailability.unavailable
        ? sceneAvailabilityUnavailableFreshFor
        : sceneAvailabilityFreshFor;
    return DateTime.now().difference(checkedAt!) < window;
  }

  Map<String, Object?> toJson() => {
    'a': availability.index,
    'd': probeDelayMs,
    'p': passedTargets,
    't': totalTargets,
    'at': checkedAt?.millisecondsSinceEpoch,
    'r': reason,
  };

  static SceneNodeVerdict? fromJson(Object? value) {
    if (value is! Map) return null;
    final index = value['a'];
    if (index is! int || index < 0 || index > 1) return null;
    final at = value['at'];
    return SceneNodeVerdict(
      availability: SceneAvailability.values[index],
      probeDelayMs: value['d'] is int ? value['d'] as int : null,
      passedTargets: value['p'] is int ? value['p'] as int : 0,
      totalTargets: value['t'] is int ? value['t'] as int : 0,
      checkedAt: at is int ? DateTime.fromMillisecondsSinceEpoch(at) : null,
      reason: value['r'] is String ? value['r'] as String : null,
    );
  }
}

const sceneAvailabilityFreshFor = Duration(hours: 2);
const sceneAvailabilityUnavailableFreshFor = Duration(minutes: 30);

/// iOS keeps 6 for extension memory; Android/desktop run 12.
int get sceneAvailabilityConcurrency => system.isIOS ? 6 : 12;

/// Verdicts publish in batches: every 500ms or 12 nodes, so one
/// sweep re-sorts the list at most a handful of times.
const sceneAvailabilityBatchSize = 12;
const sceneAvailabilityBatchInterval = Duration(milliseconds: 500);
const sceneAvailabilityPrefsKey = 'scene_availability_verdicts_v1';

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

/// Two-stage AI verdict (v0.2.42): the main target passing alone
/// makes the node available; the other targets are background
/// record only. When the main target fails, one of the remaining
/// targets passing still makes it available, so unavailable
/// requires the main target plus every remaining target to fail.
/// [delays] is main-first; a null entry after the first means
/// "not probed yet" only when [mainOnly] is set.
SceneNodeVerdict evaluateAiSceneVerdict({
  required int? mainDelay,
  required List<int?> restDelays,
  DateTime? checkedAt,
}) {
  if (mainDelay != null && mainDelay >= 0) {
    final passed =
        1 + restDelays.where((delay) => delay != null && delay >= 0).length;
    return SceneNodeVerdict(
      availability: SceneAvailability.available,
      probeDelayMs: mainDelay,
      passedTargets: passed,
      totalTargets: 1 + restDelays.length,
      checkedAt: checkedAt ?? DateTime.now(),
    );
  }
  return evaluateSceneVerdict(
    delays: [mainDelay, ...restDelays],
    minPass: 1,
    checkedAt: checkedAt,
  );
}

/// Region-policy verdict, decided without probing: AI应用 never
/// uses HK/MO/CN exits, other scenes never use CN exits.
SceneNodeVerdict? regionPolicyVerdict(
  CatalogNode node,
  OverseasScenario scenario,
) {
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
    this.sweepDone = 0,
    this.sweepTotal = 0,
    this.frozenOrder,
    this.sweepingScenarioKey,
  });

  /// scenario storageKey -> node name -> verdict
  final Map<String, Map<String, SceneNodeVerdict>> verdicts;
  final bool sweeping;
  final Map<OverseasScenario, SceneTargets>? targetsOverride;

  /// Sweep progress for the 已检测 X/共 Y line.
  final int sweepDone;
  final int sweepTotal;

  /// Visible node names captured when the sweep started; while
  /// sweeping, membership and order stay exactly this.
  final List<String>? frozenOrder;
  final String? sweepingScenarioKey;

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

  SceneAvailabilityState copyWith({
    Map<String, Map<String, SceneNodeVerdict>>? verdicts,
    bool? sweeping,
    Map<OverseasScenario, SceneTargets>? targetsOverride,
    int? sweepDone,
    int? sweepTotal,
    List<String>? frozenOrder,
    String? sweepingScenarioKey,
    bool clearFrozen = false,
  }) {
    return SceneAvailabilityState(
      verdicts: verdicts ?? this.verdicts,
      sweeping: sweeping ?? this.sweeping,
      targetsOverride: targetsOverride ?? this.targetsOverride,
      sweepDone: sweepDone ?? this.sweepDone,
      sweepTotal: sweepTotal ?? this.sweepTotal,
      frozenOrder: clearFrozen ? null : frozenOrder ?? this.frozenOrder,
      sweepingScenarioKey: clearFrozen
          ? null
          : sweepingScenarioKey ?? this.sweepingScenarioKey,
    );
  }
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
    final da = a.$2.delayMs ?? va.probeDelayMs ?? 1 << 30;
    final db = b.$2.delayMs ?? vb.probeDelayMs ?? 1 << 30;
    final byDelay = (da < 0 ? 1 << 29 : da).compareTo(db < 0 ? 1 << 29 : db);
    if (byDelay != 0) return byDelay;
    return a.$1.compareTo(b.$1);
  });
  return [for (final entry in indexed) entry.$2];
}

/// Home list for [scenario]: nodes known not to support the
/// scene are hidden, not greyed; the rest keep the scene delay
/// order. While a sweep for this scene runs, the list is the
/// frozen membership/order from sweep start (first screen shows
/// at once from cached verdicts, new verdicts only update row
/// state); sorting and hiding land once when the sweep ends.
List<CatalogNode> visibleNodesForScene(
  List<CatalogNode> nodes,
  OverseasScenario scenario,
  SceneAvailabilityState availability,
) {
  final frozen = availability.frozenOrder;
  if (availability.sweeping &&
      frozen != null &&
      availability.sweepingScenarioKey == scenario.canonical.storageKey) {
    final byName = {for (final node in nodes) node.name: node};
    return [for (final name in frozen) ?byName[name]];
  }
  return [
    for (final node in sortNodesForScene(nodes, scenario, availability))
      if (!availability.isKnownUnavailable(node, scenario)) node,
  ];
}

class SceneAvailabilityNotifier extends Notifier<SceneAvailabilityState> {
  var _generation = 0;
  OverseasScenario? _sweepingScenario;
  DateTime? _targetsFetchedAt;
  var _persistedLoaded = false;

  @override
  SceneAvailabilityState build() {
    unawaited(_loadPersisted());
    return const SceneAvailabilityState();
  }

  /// 取消进行中的场景探测（手动测试取消时调用）。
  void cancelSweep() {
    _generation++;
    _sweepingScenario = null;
    if (state.sweeping) {
      state = state.copyWith(sweeping: false, clearFrozen: true);
    }
  }

  void clear() {
    _generation++;
    _sweepingScenario = null;
    state = const SceneAvailabilityState();
    unawaited(_persist(const {}));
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

  Future<void> _loadPersisted() async {
    if (_persistedLoaded) return;
    _persistedLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(sceneAvailabilityPrefsKey);
      if (raw == null || raw.isEmpty || !ref.mounted) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final verdicts = <String, Map<String, SceneNodeVerdict>>{};
      for (final entry in decoded.entries) {
        if (entry.value is! Map) continue;
        final byNode = <String, SceneNodeVerdict>{};
        for (final node in (entry.value as Map).entries) {
          final verdict = SceneNodeVerdict.fromJson(node.value);
          if (verdict != null && verdict.fresh) {
            byNode['${node.key}'] = verdict;
          }
        }
        if (byNode.isNotEmpty) verdicts['${entry.key}'] = byNode;
      }
      if (verdicts.isEmpty || !ref.mounted) return;
      // Live verdicts win over persisted ones for the same node.
      state = state.copyWith(
        verdicts: {
          for (final entry in verdicts.entries)
            entry.key: {...entry.value, ...?state.verdicts[entry.key]},
          for (final entry in state.verdicts.entries)
            if (!verdicts.containsKey(entry.key)) entry.key: entry.value,
        },
      );
    } catch (_) {}
  }

  Future<void> _persist(
    Map<String, Map<String, SceneNodeVerdict>> verdicts,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        sceneAvailabilityPrefsKey,
        jsonEncode({
          for (final entry in verdicts.entries)
            entry.key: {
              for (final node in entry.value.entries)
                if (node.value.fresh) node.key: node.value.toJson(),
            },
        }),
      );
    } catch (_) {}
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
        state = state.copyWith(targetsOverride: override);
      }
    } catch (_) {}
  }

  /// Probes every usable, policy-eligible node for [scenario]
  /// through its own exit. No-op while the core is not connected.
  /// Fresh verdicts are kept unless [force], so switching away
  /// and back inside the cache window never re-probes.
  Future<void> sweep(
    OverseasScenario scenario, {
    bool force = false,
    bool manual = false,
  }) async {
    final target = scenario.canonical;
    if (ref.read(coreStatusProvider) != CoreStatus.connected) return;
    // 探活会话的连通不触发自动探测：会话结束会把未探完的
    // 节点误记不可用；手动测试显式 manual 探测并等它完成。
    if (!manual && ref.read(coreActionProvider.notifier).probeSessionActive) {
      return;
    }
    if (state.sweeping && _sweepingScenario == target && !force) return;
    final generation = ++_generation;
    await _loadPersisted();
    await _refreshTargets();
    if (generation != _generation || !ref.mounted) return;
    final targets = sceneTargetsFor(target, overrides: state.targetsOverride);
    final existing = state.verdicts[target.storageKey] ?? const {};
    final catalog = _catalog();
    final candidates = [
      for (final node in catalog)
        if (node.inSubscription &&
            regionPolicyVerdict(node, target) == null &&
            (force || !(existing[node.name]?.fresh ?? false)))
          node,
    ];
    if (candidates.isEmpty) return;
    _sweepingScenario = target;
    final frozen = [
      for (final node in visibleNodesForScene(
        catalog,
        target,
        state.copyWith(clearFrozen: true),
      ))
        node.name,
    ];
    state = state.copyWith(
      sweeping: true,
      sweepDone: 0,
      sweepTotal: candidates.length,
      frozenOrder: frozen,
      sweepingScenarioKey: target.storageKey,
    );
    final probe = ref.read(proxiesActionProvider.notifier).probeProxy;
    Future<int?> probeOne(String nodeName, String url) =>
        probe(proxyName: nodeName, testUrl: url, timeout: sceneVerifyTimeout)
            .timeout(sceneVerifyTimeout, onTimeout: () => null)
            .catchError((Object _) => null);
    final results = <String, SceneNodeVerdict>{};
    final background = <Future<void>>[];
    var done = 0;
    var sincePublish = 0;
    var lastPublish = DateTime.now();
    void publish({bool forcePublish = false}) {
      if (!ref.mounted || generation != _generation) return;
      final due =
          forcePublish ||
          sincePublish >= sceneAvailabilityBatchSize ||
          DateTime.now().difference(lastPublish) >=
              sceneAvailabilityBatchInterval;
      if (!due) return;
      sincePublish = 0;
      lastPublish = DateTime.now();
      state = state.copyWith(
        verdicts: {
          ...state.verdicts,
          target.storageKey: {
            ...?state.verdicts[target.storageKey],
            ...results,
          },
        },
        sweepDone: done,
      );
    }

    Future<SceneNodeVerdict> probeNode(CatalogNode node) async {
      if (target.isAi && targets.urls.isNotEmpty) {
        final mainDelay = await probeOne(node.name, targets.urls.first);
        if (mainDelay != null && mainDelay >= 0) {
          // Background record only: never changes the verdict.
          background.add(
            Future.wait([
                  for (final url in targets.urls.skip(1))
                    probeOne(node.name, url),
                ])
                .then((rest) {
                  if (!ref.mounted || generation != _generation) return;
                  final recorded = evaluateAiSceneVerdict(
                    mainDelay: mainDelay,
                    restDelays: rest,
                    checkedAt: results[node.name]?.checkedAt,
                  );
                  results[node.name] = recorded;
                  publish(forcePublish: true);
                })
                .catchError((Object _) {}),
          );
          return evaluateAiSceneVerdict(
            mainDelay: mainDelay,
            restDelays: List<int?>.filled(targets.urls.length - 1, null),
          );
        }
        final rest = await Future.wait([
          for (final url in targets.urls.skip(1)) probeOne(node.name, url),
        ]);
        return evaluateAiSceneVerdict(mainDelay: mainDelay, restDelays: rest);
      }
      final delays = await Future.wait([
        for (final url in targets.urls) probeOne(node.name, url),
      ]);
      return evaluateSceneVerdict(delays: delays, minPass: targets.minPass);
    }

    var index = 0;
    Future<void> worker() async {
      while (index < candidates.length && generation == _generation) {
        final node = candidates[index++];
        results[node.name] = await probeNode(node);
        done++;
        sincePublish++;
        publish();
      }
    }

    try {
      await Future.wait([
        for (var i = 0; i < sceneAvailabilityConcurrency; i++) worker(),
      ]);
      publish(forcePublish: true);
      unawaited(Future.wait(background).catchError((Object _) => <void>[]));
    } finally {
      if (generation == _generation) _sweepingScenario = null;
      if (ref.mounted && generation == _generation) {
        final verdicts = {
          ...state.verdicts,
          target.storageKey: {...existing, ...results},
        };
        state = state.copyWith(
          verdicts: verdicts,
          sweeping: false,
          sweepDone: done,
          clearFrozen: true,
        );
        unawaited(_persist(verdicts));
      }
    }
  }
}

final sceneAvailabilityProvider =
    NotifierProvider<SceneAvailabilityNotifier, SceneAvailabilityState>(
      SceneAvailabilityNotifier.new,
    );
