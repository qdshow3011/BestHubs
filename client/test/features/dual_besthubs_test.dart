import 'package:shtong/common/app_flavor.dart';
import 'package:shtong/enum/enum.dart';
import 'package:shtong/features/quick_connect/help_view.dart';
import 'package:shtong/features/quick_connect/scenario.dart';
import 'package:shtong/features/xboard/device_identity.dart';
import 'package:shtong/models/models.dart';
import 'package:shtong/providers/providers.dart';
import 'package:shtong/views/navigation.dart';
import 'package:shtong/ui/icons/app_glyphs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pure VPN flavor is the default identity of this branch', () {
    expect(isPureVpnFlavor, isTrue);
    expect(pureVpnBundleId, 'com.getbesthubs.vpn');
    expect(pureVpnTunnelBundleId, 'com.getbesthubs.vpn.PacketTunnel');
    expect(pureVpnAppGroupId, 'group.com.getbesthubs.vpn');
  });

  test('scene choices include AI应用 node scene (v0.2.24)', () {
    expect(sceneChoices, [
      OverseasScenario.general,
      OverseasScenario.work,
      OverseasScenario.ai,
    ]);
    expect(OverseasScenario.ai.canonical, OverseasScenario.ai);
    expect(OverseasScenarioInfo.fromStorageKey('ai'), OverseasScenario.ai);
    expect(OverseasScenarioInfo.fromStorageKey('chatgpt'), OverseasScenario.ai);
    expect(OverseasScenarioInfo.fromStorageKey('work'), OverseasScenario.work);
  });

  test('AI and apps entries land on the connect page', () {
    final items = [
      NavigationItem(
        glyph: AppGlyphs.dashboard,
        label: PageLabel.dashboard,
        builder: (_) => const SizedBox(),
      ),
      NavigationItem(
        glyph: AppGlyphs.account,
        label: PageLabel.mine,
        builder: (_) => const SizedBox(),
      ),
    ];
    expect(shownPageLabelOf(PageLabel.ai, items), PageLabel.dashboard);
    expect(shownPageLabelOf(PageLabel.apps, items), PageLabel.dashboard);
    expect(shownPageLabelOf(PageLabel.config, items), PageLabel.mine);
  });

  test('independent account and connection exclusion notes remain', () {
    expect(sharedAccountNote, contains('账号与余额独立'));
    expect(sharedAccountNote, contains('不共享'));
    expect(connectionExclusionNote, contains('只能运行一个 VPN'));
  });

  test('shared device id is a stable hash, never the raw vendor id', () {
    final id = sharedDeviceIdOf('vendor-123');
    expect(id, sharedDeviceIdOf('vendor-123'));
    expect(id, isNot(contains('vendor-123')));
    expect(id.length, 64);
  });

  test('manual carries no AI entry wording', () {
    final text = ClientManualView.pureSections
        .map((section) => '${section.$1} ${section.$2}')
        .join('\n');
    expect(text, isNot(contains('AI模型配置')));
    expect(text, isNot(contains('Token')));
    expect(text, contains('同一时刻系统只能运行一个 VPN 连接'));
    expect(text, contains('手工选择优先'));
  });

  test('pure VPN bottom menu is home config data mine', () {
    final labels = navigation
        .getItems()
        .map((item) => item.label)
        .where((label) => label != PageLabel.logs)
        .toList();
    expect(labels, [
      PageLabel.dashboard,
      PageLabel.config,
      PageLabel.data,
      PageLabel.mine,
    ]);
  });
}
