import 'package:flutter_test/flutter_test.dart';
import 'package:shtong/features/quick_connect/logic.dart';
import 'package:shtong/features/quick_connect/scenario.dart';
import 'package:shtong/features/quick_connect/scene_availability.dart';
import 'package:shtong/features/quick_connect/scene_verify.dart';
import 'package:shtong/features/xboard/beta_view.dart';

void main() {
  test('CN-flag Taiwan/Hong Kong nodes are not mainland exits', () {
    expect(
      regionCodeOf(name: '🇨🇳 台湾 V1 | IEPL专线、ChatGPT、Netflix(TW) | 3x'),
      'TW',
    );
    expect(regionCodeOf(name: '🇨🇳 台湾 I1 | AI、动态IP | 2x'), 'TW');
    expect(regionCodeOf(name: '🇭🇰 台湾 M2 | 港澳B站、Netflix(TW) | 3x'), 'TW');
    expect(regionCodeOf(name: '🇨🇳 中国大陆节点'), 'CN');
  });

  test('general scene keeps Taiwan nodes eligible', () {
    const node = CatalogNode(
      name: '🇨🇳 台湾 V1 | IEPL专线 | 3x',
      groupName: 'kaisheng',
    );
    expect(scenarioEligible(node, OverseasScenario.general), isTrue);
    expect(scenarioEligible(node, OverseasScenario.ai), isTrue);
  });

  test('general/work probes have a second lightweight target', () {
    expect(
      builtinSceneTargets[OverseasScenario.general]!.urls.length,
      greaterThanOrEqualTo(2),
    );
    expect(builtinSceneTargets[OverseasScenario.general]!.minPass, 1);
    expect(
      builtinSceneTargets[OverseasScenario.work]!.urls.length,
      greaterThanOrEqualTo(2),
    );
  });

  test('failed scene verdict expires fast, pass stands longer', () {
    final failed = SceneNodeVerdict(
      availability: SceneAvailability.unavailable,
      checkedAt: DateTime.now().subtract(const Duration(minutes: 6)),
    );
    final passed = SceneNodeVerdict(
      availability: SceneAvailability.available,
      checkedAt: DateTime.now().subtract(const Duration(minutes: 6)),
    );
    expect(failed.fresh, isFalse);
    expect(passed.fresh, isTrue);
  });

  test('cold start unknown nodes stay visible in general scene', () {
    const nodes = [
      CatalogNode(name: '🇯🇵 日本 I0', groupName: 'kaisheng'),
      CatalogNode(name: '🇨🇳 台湾 V1', groupName: 'kaisheng'),
      CatalogNode(name: '🇺🇸 美国 V0', groupName: 'kaisheng'),
    ];
    final visible = visibleNodesForScene(
      nodes,
      OverseasScenario.general,
      const SceneAvailabilityState(),
    );
    expect(visible.length, 3);
  });

  test('beta labels', () {
    expect(betaReportStatusLabel('pending'), '待审');
    expect(betaReportStatusLabel('approved_half'), '减半通过');
    expect(betaReportTypeLabel('problem'), '有效问题');
  });
}
