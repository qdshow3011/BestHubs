import 'dart:async';

import 'logic.dart';
import 'scenario.dart';

/// Per-node probe timeout, candidates tried, and total budget for one
/// scene pick. A first candidate usually answers in under a second;
/// five candidates keep a few dead top-ranked nodes from failing the
/// whole scene (方案七第9项) while the budget bounds the worst case.
const sceneVerifyTimeout = Duration(milliseconds: 2500);
const sceneVerifyMaxCandidates = 5;
const sceneVerifyTotalBudget = Duration(seconds: 12);

/// A node that failed a live probe stays demoted this long.
const sceneVerifyDemoteDuration = Duration(minutes: 10);

/// Scene availability targets (v0.2.24): the real domains a scene's
/// traffic goes to. A node is available for a scene only when at
/// least [SceneTargets.minPass] targets answer through that node's
/// exit (core testDelay, current connection untouched). AI应用
/// targets the US top-model services; two-stage verdict
/// (v0.2.42): the main target passing alone is available, the
/// rest are background record, and unavailable needs every
/// target to fail. The server can
/// override this list (GET /client/scene-targets); the built-in
/// list is the fallback and the口径 never changes silently.
class SceneTargets {
  const SceneTargets({required this.urls, required this.minPass});

  final List<String> urls;
  final int minPass;
}

const builtinSceneTargets = <OverseasScenario, SceneTargets>{
  OverseasScenario.general: SceneTargets(
    urls: ['https://www.google.com', 'https://cp.cloudflare.com/generate_204'],
    minPass: 1,
  ),
  OverseasScenario.work: SceneTargets(
    urls: [
      'https://www.google.com',
      'https://github.com',
      'https://cp.cloudflare.com/generate_204',
    ],
    minPass: 1,
  ),
  OverseasScenario.ai: SceneTargets(
    urls: [
      'https://chatgpt.com',
      'https://claude.ai',
      'https://gemini.google.com',
    ],
    minPass: 2,
  ),
};

SceneTargets sceneTargetsFor(
  OverseasScenario scenario, {
  Map<OverseasScenario, SceneTargets>? overrides,
}) {
  final canonical = scenario.canonical;
  return overrides?[canonical] ??
      builtinSceneTargets[canonical] ??
      builtinSceneTargets[OverseasScenario.general]!;
}

/// The real domain a scene's traffic goes to; the probe requests it
/// through the candidate node, so a pass proves the node carries the scene.
String sceneProbeUrl(OverseasScenario scenario, AiApp app) {
  if (scenario == OverseasScenario.ai) {
    return switch (app) {
      AiApp.chatgpt => 'https://chatgpt.com',
      AiApp.claude => 'https://claude.ai',
      AiApp.muse => 'https://www.meta.ai',
      AiApp.gemini => 'https://gemini.google.com',
      AiApp.general => 'https://chatgpt.com',
    };
  }
  return switch (scenario) {
    OverseasScenario.streaming => 'https://www.youtube.com',
    OverseasScenario.social => 'https://www.google.com',
    OverseasScenario.work => 'https://www.google.com',
    OverseasScenario.smart => 'https://www.google.com',
    OverseasScenario.global => 'https://www.google.com',
    OverseasScenario.general => 'https://www.google.com',
    OverseasScenario.ai => 'https://chatgpt.com',
  };
}

class SceneVerifyAttempt {
  const SceneVerifyAttempt({required this.nodeName, this.delayMs});

  final String nodeName;

  /// Measured delay in ms; null when the probe failed or timed out.
  final int? delayMs;

  bool get passed => delayMs != null && delayMs! >= 0;
}

class SceneVerifyResult {
  const SceneVerifyResult({
    required this.tried,
    this.node,
    this.delayMs,
    this.verifiedAt,
  });

  /// First candidate that answered the probe, or null when all failed.
  final CatalogNode? node;
  final int? delayMs;
  final DateTime? verifiedAt;
  final List<SceneVerifyAttempt> tried;

  bool get passed => node != null;
}

/// Walks ranked [candidates] in order, probing each through [probe] until
/// one answers. The probe never switches anything, so the current
/// connection is untouched until a winner is found.
Future<SceneVerifyResult> verifySceneNodes({
  required List<CatalogNode> candidates,
  required String probeUrl,
  required Future<int?> Function(CatalogNode node, String probeUrl) probe,
  int maxCandidates = sceneVerifyMaxCandidates,
  Duration totalBudget = sceneVerifyTotalBudget,
  Duration perCandidateTimeout = sceneVerifyTimeout,
}) async {
  final tried = <SceneVerifyAttempt>[];
  final deadline = DateTime.now().add(totalBudget);
  for (final node in candidates.take(maxCandidates)) {
    final remaining = deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) break;
    // Dart-side cap: a probe that never answers (core wedged, socket
    // hanging) must not hold the pick past its budget.
    final cap = remaining < perCandidateTimeout
        ? remaining
        : perCandidateTimeout;
    int? delayMs;
    try {
      delayMs = await probe(node, probeUrl).timeout(cap);
    } catch (_) {
      delayMs = null;
    }
    tried.add(SceneVerifyAttempt(nodeName: node.name, delayMs: delayMs));
    if (delayMs != null && delayMs >= 0) {
      return SceneVerifyResult(
        node: node,
        delayMs: delayMs,
        verifiedAt: DateTime.now(),
        tried: tried,
      );
    }
  }
  return SceneVerifyResult(tried: tried);
}

/// Session verification record: which nodes failed a live probe lately
/// (demoted in the next ranking) and when each node last passed.
class SceneVerifyState {
  const SceneVerifyState({
    this.failedAt = const {},
    this.verifiedAt = const {},
  });

  final Map<String, DateTime> failedAt;
  final Map<String, DateTime> verifiedAt;

  Set<String> demotedNames({DateTime? now}) {
    final at = now ?? DateTime.now();
    return {
      for (final entry in failedAt.entries)
        if (at.difference(entry.value) < sceneVerifyDemoteDuration &&
            (verifiedAt[entry.key]?.isBefore(entry.value) ?? true))
          entry.key,
    };
  }

  DateTime? verifiedAtFor(String nodeName) => verifiedAt[nodeName];
}

/// A verification older than this is shown as expired, not as fresh.
const sceneVerifyFreshFor = Duration(minutes: 30);

bool sceneVerificationExpired(DateTime verifiedAt, {DateTime? now}) {
  return (now ?? DateTime.now()).difference(verifiedAt) > sceneVerifyFreshFor;
}

String showHourMinute(DateTime time) {
  return time.toLocal().toString().substring(11, 16);
}
