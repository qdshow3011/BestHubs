import 'dart:async';

import 'package:shtong/common/common.dart';
import 'package:shtong/enum/enum.dart';
import 'package:shtong/features/quick_connect/auto_connect.dart';
import 'package:shtong/features/quick_connect/scenario.dart';
import 'package:shtong/features/quick_connect/logic.dart';
import 'package:shtong/features/quick_connect/scene_availability.dart';
import 'package:shtong/features/quick_connect/scene_pick.dart';
import 'package:shtong/features/quick_connect/state.dart';
import 'package:shtong/features/xboard/scheme3.dart';
import 'package:shtong/features/xboard/scheme5.dart';
import 'package:shtong/features/xboard/state.dart';
import 'package:shtong/features/xboard/view.dart';
import 'package:shtong/providers/providers.dart';
import 'package:shtong/ui/icons/icons.dart';
import 'package:shtong/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'stats_logic.dart';

/// Cold-start routing (v0.2.25, BestHubs):
/// - not registered / not logged in: the startup home IS the
///   register/login page;
/// - registered history account: auto-login from the persisted
///   session, then the startup function page (scene selection and
///   connection start, no node list: the node is auto-picked for
///   the scene); confirming there enters home.
/// No signing terms are shown on any startup page (user ruling
/// 2026-12-27); the full text stays viewable from the tools page.
/// Other flavors keep the previous gate (login pushed over home).
class StartupGate extends ConsumerStatefulWidget {
  const StartupGate({super.key, required this.child});

  static var enabled = true;

  final Widget child;

  @override
  ConsumerState<StartupGate> createState() => _StartupGateState();
}

enum _StartupPhase { loading, auth, function, done }

class _StartupGateState extends ConsumerState<StartupGate> {
  var _handled = false;
  var _open = false;
  var _phase = _StartupPhase.loading;

  @override
  void initState() {
    super.initState();
    // Logout (v0.2.30) lands back on the login/startup page: the
    // gate only ran at cold start before, so a mid-session logout
    // stayed on the home shell with a dead session.
    ref.listenManual(xboardProvider.select((state) => state.authed), (
      previous,
      next,
    ) {
      if (previous == true &&
          !next &&
          isPureVpnFlavor &&
          StartupGate.enabled &&
          mounted &&
          _phase == _StartupPhase.done) {
        setState(() => _phase = _StartupPhase.auth);
      }
    });
    if (StartupGate.enabled) unawaited(_check());
  }

  Future<void> _check() async {
    final notifier = ref.read(xboardProvider.notifier);
    await notifier.init().catchError((Object _) {});
    if (!mounted || _handled) return;
    // init() already kicked the account sync off in the background;
    // awaiting a second full sync here doubled cold-start login time.
    _handled = true;
    if (!isPureVpnFlavor) {
      final gate = startupGateOf(
        initialized: ref.read(xboardProvider).initialized,
        authed: ref.read(xboardProvider).authed,
      );
      if (gate == StartupGateKind.login) await _openLogin();
      return;
    }
    setState(() {
      _phase = ref.read(xboardProvider).authed
          ? _StartupPhase.function
          : _StartupPhase.auth;
    });
  }

  Future<void> _openLogin() async {
    if (_open || !mounted) return;
    _open = true;
    await pushNestedPage<void>(context, const XboardView());
    _open = false;
  }

  @override
  Widget build(BuildContext context) {
    if (!isPureVpnFlavor || !StartupGate.enabled) return widget.child;
    return switch (_phase) {
      _StartupPhase.loading => Scaffold(
        title: 'BestHubs',
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              Text(
                'BestHubs',
                style: AppTextStyle.title1.of(context, emphasized: true),
              ),
              const ActivityIndicator(size: 24),
            ],
          ),
        ),
      ),
      _StartupPhase.auth => XboardView(
        onAuthed: () {
          if (mounted) setState(() => _phase = _StartupPhase.function);
        },
      ),
      _StartupPhase.function => _StartupFunctionPage(
        onEnter: () {
          // Confirming enters the home tab, whatever tab the shell
          // was left on (logout from 我的 kept that tab selected, so
          // re-login landed back on 我的 instead of 首页).
          ref
              .read(currentPageLabelProvider.notifier)
              .toPage(PageLabel.dashboard);
          if (mounted) setState(() => _phase = _StartupPhase.done);
        },
      ),
      _StartupPhase.done => widget.child,
    };
  }
}

/// Startup function page: scene selection and the connection
/// start; confirming enters the app home. Shown once per cold
/// start after auto-login / login / register. No nodes are shown
/// here (v0.2.27): picking a scene, or flipping the connection on,
/// auto-picks the best node for that scene through the scene pick;
/// the home list then shows only that scene's supporting nodes.
/// No signing terms on this page.
class _StartupFunctionPage extends ConsumerStatefulWidget {
  const _StartupFunctionPage({required this.onEnter});

  final VoidCallback onEnter;

  @override
  ConsumerState<_StartupFunctionPage> createState() =>
      _StartupFunctionPageState();
}

class _StartupFunctionPageState extends ConsumerState<_StartupFunctionPage> {
  var _autoStep = 0;
  String? _autoNotice;
  // 方案5七: 本次冷启动已手工选场景, 自动链立即取消让路。
  var _manualSceneChosen = false;

  @override
  void initState() {
    super.initState();
    unawaited(_coldStartAutoChain());
    ref.listenManual(coreStatusProvider, (_, next) {
      if (next == CoreStatus.connected) {
        unawaited(ref.read(proxiesActionProvider.notifier).updateGroups());
        unawaited(
          ref
              .read(sceneAvailabilityProvider.notifier)
              .sweep(ref.read(overseasScenarioProvider).canonical),
        );
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(coreStatusProvider) == CoreStatus.connected) {
        unawaited(
          ref
              .read(sceneAvailabilityProvider.notifier)
              .sweep(ref.read(overseasScenarioProvider).canonical),
        );
      }
    });
  }

  /// 方案3三：冷启动强制普通跨境→自动测连通→自动连接；
  /// 手动断开持久化尊重、余额不足/停用不假连、手动节点被尊重
  /// （scenePick 内部口径）。
  Future<void> _coldStartAutoChain() async {
    await ref.read(overseasScenarioProvider.notifier).ensureLoaded();
    if (!mounted ||
        !autoChainMayContinue(manualSceneChosen: _manualSceneChosen)) {
      return;
    }
    ref
        .read(overseasScenarioProvider.notifier)
        .select(OverseasScenario.general);
    setState(() => _autoStep = 1);
    await ref.read(autoConnectProvider.notifier).ensureLoaded();
    if (!mounted ||
        !autoChainMayContinue(manualSceneChosen: _manualSceneChosen)) {
      return;
    }
    final account = ref.read(xboardProvider);
    final action = startupAutoAction(
      authed: account.authed,
      manualDisconnected: ref.read(autoConnectProvider).manualDisconnected,
      accountStatus: account.accountStatus,
      knownNodeCount: account.servers.length,
    );
    if (action != StartupAutoAction.autoConnect) {
      setState(() {
        _autoStep = 0;
        _autoNotice = startupBlockedNotice(action, account.accountStatus);
      });
      return;
    }
    if (ref.read(isStartProvider) &&
        ref.read(coreStatusProvider) == CoreStatus.connected) {
      setState(() => _autoStep = 3);
      return;
    }
    setState(() => _autoStep = 2);
    final act = homeConnectAction(isAndroid: system.isAndroid, value: true);
    if (act.enableVpnSetting) {
      ref
          .read(vpnSettingProvider.notifier)
          .update((state) => state.copyWith(enable: true));
    }
    await ref.read(scenePickProvider.notifier).apply(OverseasScenario.general);
    if (!mounted ||
        !autoChainMayContinue(manualSceneChosen: _manualSceneChosen)) {
      return;
    }
    final pick = ref.read(scenePickProvider);
    setState(() {
      _autoStep = pick.phase == ScenePickPhase.done ? 3 : 0;
      _autoNotice = pick.phase == ScenePickPhase.done
          ? null
          : '自动测连通未找到可用节点，未假连；可重试或换场景。';
    });
  }

  String _sceneLabel(OverseasScenario scenario) {
    final l10n = context.appLocalizations;
    return switch (scenario.canonical) {
      OverseasScenario.general => l10n.sceneGeneral,
      OverseasScenario.work => l10n.sceneOfficeSocial,
      _ => l10n.overseasScenarioAi,
    };
  }

  void _setRunning(bool value) {
    if (!value) {
      ref.read(autoConnectProvider.notifier).markManualDisconnect();
      unawaited(
        ref
            .read(setupActionProvider.notifier)
            .setRunning(false)
            .then<void>((_) {}, onError: (Object _) {}),
      );
      return;
    }
    // No node is chosen on this page: switching on auto-picks the
    // best node for the current scene (the pick starts the core,
    // probes candidates through their exits and selects the
    // winner), instead of reusing whatever node was focused.
    _manualSceneChosen = true;
    ref.read(autoConnectProvider.notifier).markManualConnect();
    final act = homeConnectAction(isAndroid: system.isAndroid, value: true);
    if (act.enableVpnSetting) {
      ref
          .read(vpnSettingProvider.notifier)
          .update((state) => state.copyWith(enable: true));
    }
    unawaited(
      ref
          .read(scenePickProvider.notifier)
          .apply(ref.read(overseasScenarioProvider).canonical),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final scenario = ref.watch(overseasScenarioProvider).canonical;
    final pick = ref.watch(scenePickProvider);
    final running = ref.watch(isStartProvider);
    final coreStatus = ref.watch(coreStatusProvider);
    final email = ref.watch(xboardProvider.select((state) => state.email));
    final connected = running && coreStatus == CoreStatus.connected;
    return Scaffold(
      title: 'BestHubs',
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          generateSection(
            title: localizeZh('启动'),
            items: [
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.account),
                title: Text(
                  email.isEmpty
                      ? localizeZh('已自动登录')
                      : localizeZh('已自动登录：$email'),
                ),
                subtitle: Text(localizeZh('选择场景后自动优选节点并连接，确定后进入首页。')),
              ),
            ],
          ),
          generateSection(
            title: l10n.homeScenePick,
            footer: localizeZh(
              '点场景即连接并按场景自动优选节点，启动页不显示节点；进入首页后只显示支持当前场景的节点，按延迟从短到长排列。',
            ),
            items: [
              for (final item in sceneChoices)
                DecorationListItem(
                  leading: GlyphIcon(
                    item == scenario ? AppGlyphs.checkCircle : AppGlyphs.target,
                    color: item == scenario
                        ? context.colorScheme.primary
                        : null,
                  ),
                  title: Text(_sceneLabel(item)),
                  subtitle: item == scenario && pick.verifying
                      ? Text(l10n.sceneVerifying)
                      : item == scenario && pick.phase == ScenePickPhase.failed
                      ? Text(localizeZh('优选失败，请重试，或进入首页手工选节点。'))
                      : item == scenario &&
                            pick.scenario == scenario &&
                            pick.phase == ScenePickPhase.done &&
                            pick.nodeName != null
                      ? Text(localizeZh('已按场景自动优选节点'))
                      : null,
                  isSelected: item == scenario,
                  onPressed: () {
                    // 方案5七: 手工优先, 立即取消自动链并即时选中;
                    // 失败保留所选明示, 不跳回普通跨境。
                    _manualSceneChosen = true;
                    setState(() {
                      _autoStep = 0;
                      _autoNotice = null;
                    });
                    ref.read(autoConnectProvider.notifier).markManualConnect();
                    unawaited(
                      ref
                          .read(scenePickProvider.notifier)
                          .apply(item, keepSelectedOnFailure: true),
                    );
                  },
                ),
            ],
          ),
          generateSection(
            items: [
              ListItem.toggle(
                leading: const GlyphIcon(AppGlyphs.vpn),
                title: Text(
                  connected ? l10n.homeConnected : l10n.homeNotConnected,
                ),
                subtitle: Text(
                  localizeZh(
                    _autoNotice ??
                        switch (_autoStep) {
                          1 => '已选普通跨境，准备测连通…',
                          2 => '测连通并自动连接中…',
                          3 => '已自动连接',
                          _ => '打开即按当前场景自动优选节点并连接',
                        },
                  ),
                ),
                value: running,
                onChanged: _setRunning,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SizedBox(
              height: 52,
              child: FilledButton(
                style: ButtonStyle.from(shape: AppShape.all(20)),
                onPressed: widget.onEnter,
                child: Text(localizeZh('确定，进入首页')),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
