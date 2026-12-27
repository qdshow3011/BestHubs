import 'dart:async';

import 'package:shtong/common/common.dart';
import 'package:shtong/enum/enum.dart';
import 'package:shtong/features/quick_connect/auto_connect.dart';
import 'package:shtong/features/quick_connect/scenario.dart';
import 'package:shtong/features/quick_connect/scene_pick.dart';
import 'package:shtong/features/quick_connect/state.dart';
import 'package:shtong/features/xboard/state.dart';
import 'package:shtong/features/xboard/view.dart';
import 'package:shtong/providers/providers.dart';
import 'package:shtong/ui/icons/icons.dart';
import 'package:shtong/views/disclaimer.dart';
import 'package:shtong/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'stats_logic.dart';

/// Cold-start routing (v0.2.24, BestHubs):
/// - not registered / not logged in: the startup home IS the
///   register/login page, with the signing content as an in-page
///   link and agree-to-sign as an inevitable step of submitting
///   (no copy/type-the-commitment restatement any more);
/// - registered history account: auto-login from the persisted
///   session, then the startup function page (scene selection +
///   connection start); confirming there enters the app home.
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
    if (StartupGate.enabled) unawaited(_check());
  }

  Future<void> _check() async {
    final notifier = ref.read(xboardProvider.notifier);
    await notifier.init().catchError((Object _) {});
    if (!mounted || _handled) return;
    final state = ref.read(xboardProvider);
    if (state.authed) {
      await notifier.syncAccount().catchError((Object _) {});
      if (!mounted || _handled) return;
    }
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
          if (mounted) setState(() => _phase = _StartupPhase.done);
        },
      ),
      _StartupPhase.done => widget.child,
    };
  }
}

/// Startup function page: scene selection, connection start and the
/// signing link; confirming enters the app home. Shown once per
/// cold start after auto-login / login / register.
class _StartupFunctionPage extends ConsumerStatefulWidget {
  const _StartupFunctionPage({required this.onEnter});

  final VoidCallback onEnter;

  @override
  ConsumerState<_StartupFunctionPage> createState() =>
      _StartupFunctionPageState();
}

class _StartupFunctionPageState extends ConsumerState<_StartupFunctionPage> {
  var _agreed = false;

  @override
  void initState() {
    super.initState();
    _agreed =
        ref.read(
          appSettingProvider.select((state) => state.acceptedDisclaimerVersion),
        ) >=
        disclaimerVersion;
    unawaited(ref.read(overseasScenarioProvider.notifier).ensureLoaded());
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
    if (value) {
      ref.read(autoConnectProvider.notifier).markManualConnect();
      ref.read(scenePickProvider.notifier).syncFocusSelection();
    } else {
      ref.read(autoConnectProvider.notifier).markManualDisconnect();
    }
    unawaited(
      ref
          .read(setupActionProvider.notifier)
          .setRunning(value)
          .then<void>((_) {}, onError: (Object _) {}),
    );
  }

  void _enter() {
    if (!_agreed) return;
    ref
        .read(appSettingProvider.notifier)
        .update(
          (state) =>
              state.copyWith(acceptedDisclaimerVersion: disclaimerVersion),
        );
    widget.onEnter();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final scenario = ref.watch(overseasScenarioProvider).canonical;
    final pick = ref.watch(scenePickProvider);
    final running = ref.watch(isStartProvider);
    final coreStatus = ref.watch(coreStatusProvider);
    final email = ref.watch(xboardProvider.select((state) => state.email));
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
                subtitle: Text(localizeZh('选择场景并启动连接，确定后进入首页。')),
              ),
            ],
          ),
          generateSection(
            title: l10n.homeScenePick,
            footer: localizeZh(
              'AI应用场景只保留能经节点连通美国顶级大模型服务的节点，可用节点按探测延迟排序，不可用节点置灰不可选。',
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
                      : item == scenario && pick.nodeName != null
                      ? Text(pick.nodeName!)
                      : null,
                  isSelected: item == scenario,
                  onPressed: () => unawaited(
                    ref.read(scenePickProvider.notifier).apply(item),
                  ),
                ),
            ],
          ),
          generateSection(
            items: [
              ListItem.toggle(
                leading: const GlyphIcon(AppGlyphs.vpn),
                title: Text(
                  running && coreStatus == CoreStatus.connected
                      ? l10n.homeConnected
                      : l10n.homeNotConnected,
                ),
                subtitle: Text(localizeZh('连接启动开关')),
                value: running,
                onChanged: _setRunning,
              ),
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.gavel),
                title: Text(localizeZh('签约内容')),
                subtitle: Text(localizeZh('点击查看全文')),
                trailing: const GlyphIcon(AppGlyphs.chevronForward),
                onPressed: () => unawaited(
                  BaseNavigator.push(context, const DisclaimerView()),
                ),
              ),
              ListItem.checkbox(
                title: Text(localizeZh('我已阅读并同意签约内容')),
                value: _agreed,
                onChanged: (value) => setState(() => _agreed = value ?? false),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SizedBox(
              height: 52,
              child: FilledButton(
                style: ButtonStyle.from(shape: AppShape.all(20)),
                onPressed: _agreed ? _enter : null,
                child: Text(localizeZh('确定，进入首页')),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
