import 'dart:async';
import 'dart:io';

import 'package:shtong/common/common.dart';
import 'package:shtong/features/form/form.dart';
import 'package:shtong/features/quick_connect/scenario.dart';
import 'package:shtong/features/quick_connect/state.dart';
import 'package:shtong/providers/providers.dart';
import 'package:shtong/ui/icons/icons.dart';
import 'package:shtong/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'state.dart';

String betaReportStatusLabel(String status) => switch (status) {
  'pending' => '待审',
  'approved' => '已通过',
  'approved_half' => '减半通过',
  'rejected' => '未通过',
  _ => status,
};

String betaReportTypeLabel(String type) => switch (type) {
  'problem' => '有效问题',
  'bug' => 'Bug',
  'suggestion' => '建议',
  _ => type,
};

/// 我的—内测反馈 (v0.2.39): two questions plus diagnostic consent.
/// Without consent the report is accepted but earns no reward.
class BetaFeedbackView extends ConsumerStatefulWidget {
  const BetaFeedbackView({super.key, this.initialType = 'problem'});

  final String initialType;

  @override
  ConsumerState<BetaFeedbackView> createState() => _BetaFeedbackViewState();
}

class _BetaFeedbackViewState extends ConsumerState<BetaFeedbackView> {
  final _problemController = TextEditingController();
  final _expectController = TextEditingController();
  late var _type = widget.initialType;
  var _consent = true;
  var _saving = false;

  @override
  void dispose() {
    _problemController.dispose();
    _expectController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final problem = _problemController.text.trim();
    final expectation = _expectController.text.trim();
    if (problem.length < 4 || expectation.length < 2) {
      dialogs.showBanner(localizeZh('两问必填：问题至少 4 字，期望至少 2 字'));
      return;
    }
    setState(() => _saving = true);
    try {
      final node = ref.read(focusedNodeProvider);
      final scene = ref.read(overseasScenarioProvider).canonical;
      final delayMap = ref.read(delayDataSourceProvider);
      int? delay;
      for (final byName in delayMap.values) {
        delay ??= byName[node];
      }
      final result = await ref.read(xboardProvider.notifier).betaSubmitReport({
        'type': _type,
        'problem': problem,
        'expectation': expectation,
        'diagnostic_consent': _consent,
        if (_consent)
          'diagnostic': {
            if (node != null) 'node': node,
            'scene': scene.storageKey,
            if (delay != null) 'delay_ms': delay,
            'platform': Platform.operatingSystem,
            'device': Platform.operatingSystemVersion,
          },
      });
      if (!mounted) return;
      dialogs.showBanner(
        localizeZh(
          xboardAsString(result['message']).isEmpty
              ? '报告已提交，审核目标 1–3 天，确认即到账'
              : xboardAsString(result['message']),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        dialogs.showBanner(
          userFacingErrorMessage(e, context.appLocalizations),
          level: BannerLevel.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      title: localizeZh('内测反馈'),
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          generateSection(
            title: localizeZh('报告类型'),
            items: [
              for (final type in const ['problem', 'bug', 'suggestion'])
                DecorationListItem(
                  leading: GlyphIcon(
                    _type == type ? AppGlyphs.checkCircle : AppGlyphs.info,
                  ),
                  title: Text(localizeZh(betaReportTypeLabel(type))),
                  subtitle: Text(
                    localizeZh(switch (type) {
                      'problem' => '连接失败、场景选错、延迟与实际严重不符，确认后 +7天+10GB',
                      'bug' => '崩溃、界面错误、数据不刷新，确认后 +3天+5GB',
                      _ => '建议照常收集，不奖励',
                    }),
                  ),
                  onPressed: () => setState(() => _type = type),
                ),
            ],
          ),
          generateSection(
            title: localizeZh('两问（必填）'),
            items: [
              FormRow(
                title: localizeZh('出了什么问题'),
                trailing: FormRowTextField(
                  controller: _problemController,
                  hintText: localizeZh('例如：普通跨境很多节点连不上'),
                  keyboardType: TextInputType.multiline,
                ),
              ),
              FormRow(
                title: localizeZh('期望是什么'),
                trailing: FormRowTextField(
                  controller: _expectController,
                  hintText: localizeZh('例如：希望节点都显示并能连接'),
                  keyboardType: TextInputType.multiline,
                ),
              ),
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.info),
                title: Text(
                  localizeZh('附带诊断信息（节点、场景、延迟、错误码、App版本、设备型号），不含浏览内容与访问记录'),
                ),
                subtitle: Text(
                  localizeZh(_consent ? '已授权，报告计奖励' : '未授权可提交，但不计奖励'),
                ),
                trailing: Switch(
                  value: _consent,
                  onChanged: (value) => setState(() => _consent = value),
                ),
              ),
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.send),
                title: Text(localizeZh(_saving ? '提交中…' : '提交报告')),
                subtitle: Text(localizeZh('审核目标 1–3 天，确认即到账')),
                onPressed: _saving ? null : () => unawaited(_submit()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 我的—内测奖励 (v0.2.39): granted/remaining days and GB, streak
/// progress, invite quota and link, report states, caps, ledger.
class BetaRewardsView extends ConsumerStatefulWidget {
  const BetaRewardsView({super.key});

  @override
  ConsumerState<BetaRewardsView> createState() => _BetaRewardsViewState();
}

class _BetaRewardsViewState extends ConsumerState<BetaRewardsView> {
  Map<String, Object?>? _overview;
  List<Map<String, Object?>> _reports = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final notifier = ref.read(xboardProvider.notifier);
      final overview = await notifier.betaOverview();
      final reports = await notifier.betaReports();
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _reports = reports;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = userFacingErrorMessage(e, context.appLocalizations),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _overview;
    return Scaffold(
      title: localizeZh('内测奖励'),
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          if (_error != null)
            generateSection(
              items: [
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.warning),
                  title: Text(_error!),
                  subtitle: Text(localizeZh('点按重试')),
                  onPressed: () => unawaited(_load()),
                ),
              ],
            )
          else if (d == null)
            generateSection(
              items: [DecorationListItem(title: Text(localizeZh('加载中…')))],
            )
          else ...[
            generateSection(
              title: localizeZh(
                '内测期 ${xboardAsString(d['beta_start'])} 至 ${xboardAsString(d['beta_end'])}',
              ),
              items: [
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.addCircle),
                  title: Text(
                    localizeZh(
                      '已获 +${xboardAsInt(d['granted_days'])}天 +${xboardAsInt(d['granted_gb'])}GB',
                    ),
                  ),
                  subtitle: Text(
                    localizeZh(
                      '剩余 ${xboardAsInt(d['remaining_days'])}天 / ${d['remaining_gb']}GB'
                      '${xboardAsString(d['gb_nearest_expiry']).isEmpty ? '' : '，流量最近到期 ${xboardAsString(d['gb_nearest_expiry'])}'}'
                      '；赠送天数与流量，不可提现',
                    ),
                  ),
                ),
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.clock),
                  title: Text(
                    localizeZh('连续有效使用 ${xboardAsInt(d['streak'])} 天'),
                  ),
                  subtitle: Text(
                    localizeZh(
                      '7天进度 ${xboardAsInt(d['streak']).clamp(0, 7)}/7（+7天+10GB）；'
                      '30天进度 ${xboardAsInt(d['streak']).clamp(0, 30)}/30（+30天+30GB）；'
                      '有效日≥20MB，断日清零',
                    ),
                  ),
                ),
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.link),
                  title: Text(
                    localizeZh(
                      '邀请 ${xboardAsInt(d['invited_count'])}/${xboardAsInt(d['invite_max'])} 人，双方各 +7天+10GB',
                    ),
                  ),
                  subtitle: Text(
                    localizeZh('邀请码 ${xboardAsString(d['invite_code'])}'),
                  ),
                ),
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.info),
                  title: Text(localizeZh('上限使用')),
                  subtitle: Text(
                    localizeZh(
                      '本周 +${xboardAsInt(xboardAsMap(d['cap_week'])?['days'])}天'
                      ' +${xboardAsInt(xboardAsMap(d['cap_week'])?['gb'])}GB（上限 +21天+30GB）；'
                      '总额 +${xboardAsInt(xboardAsMap(d['cap_total'])?['days'])}天'
                      ' +${xboardAsInt(xboardAsMap(d['cap_total'])?['gb'])}GB（上限 +90天+150GB）',
                    ),
                  ),
                ),
                ListItem.open(
                  leading: const GlyphIcon(AppGlyphs.send),
                  title: Text(localizeZh('提交内测反馈')),
                  subtitle: Text(localizeZh('有效问题 +7天+10GB，Bug +3天+5GB')),
                  widget: const BetaFeedbackView(),
                ),
              ],
            ),
            generateSection(
              title: localizeZh('我的报告'),
              items: [
                if (_reports.isEmpty)
                  DecorationListItem(title: Text(localizeZh('暂无报告'))),
                for (final report in _reports)
                  DecorationListItem(
                    leading: const GlyphIcon(AppGlyphs.info),
                    title: Text(
                      localizeZh(
                        '${betaReportTypeLabel(xboardAsString(report['type']))} · '
                        '${betaReportStatusLabel(xboardAsString(report['status']))}'
                        ' · +${xboardAsInt(report['reward_days'])}天'
                        ' +${xboardAsInt(report['reward_gb'])}GB',
                      ),
                    ),
                    subtitle: Text(
                      [
                        xboardAsString(report['problem']),
                        if (xboardAsString(report['review_reason']).isNotEmpty)
                          xboardAsString(report['review_reason']),
                      ].join('\n'),
                    ),
                  ),
              ],
            ),
            generateSection(
              title: localizeZh('奖励账本流水'),
              items: [
                if ((d['ledger'] as List? ?? const []).isEmpty)
                  DecorationListItem(title: Text(localizeZh('暂无流水'))),
                for (final entry
                    in (d['ledger'] as List? ?? const []).whereType<Map>().map(
                      (e) => e.cast<String, Object?>(),
                    ))
                  DecorationListItem(
                    title: Text(
                      localizeZh(
                        '${xboardAsString(entry['kind']) == 'gb' ? '流量账' : '天数账'}'
                        ' ${entry['delta']} · ${xboardAsString(entry['remark'])}',
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
