import 'dart:async';
import 'dart:math' as math;

import 'package:shtong/common/common.dart';
import 'package:shtong/features/form/form.dart';
import 'package:shtong/features/xboard/ai_usage_view.dart';
import 'package:shtong/features/xboard/billing_view.dart';
import 'package:shtong/features/xboard/models.dart';
import 'package:shtong/features/xboard/state.dart';
import 'package:shtong/ui/icons/icons.dart';
import 'package:shtong/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'stats_logic.dart';

/// Data-page block rows: the left-hand text (row title/subtitle) is
/// two sizes smaller than the list default (title 17->15, subtitle
/// 15->13); the right-hand values and page/section titles keep their
/// size (v0.2.28).
Text _leftTitle(BuildContext context, String text) =>
    Text(text, style: AppTextStyle.custom(context, size: 15, leading: 20));

Text _leftSubtitle(BuildContext context, String text) => Text(
  text,
  style: AppTextStyle.custom(
    context,
    size: 13,
    leading: 18,
  ).copyWith(color: context.colorScheme.onSurfaceVariant),
);

/// Node rows (v0.2.30): name and protocol (vless/trojan) share one
/// line — the protocol no longer drops to a subtitle line — at one
/// size below the left-title size (15 -> 14); long names truncate
/// with an ellipsis instead of wrapping or overflowing.
Text _nodeLine(BuildContext context, String name, String type) => Text(
  type.isEmpty ? name : '$name · $type',
  maxLines: 1,
  softWrap: false,
  overflow: TextOverflow.ellipsis,
  style: AppTextStyle.custom(context, size: 14, leading: 19),
);

/// Range picker shared by every daily statistic: all four ranges
/// （近5天/近30天/本月/自定义） flat, five days by default.
class StatsRangeBar extends StatelessWidget {
  const StatsRangeBar({
    super.key,
    required this.range,
    required this.onChanged,
  });

  final StatsRange range;
  final ValueChanged<StatsRange> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        context.listInsets.margin,
        8,
        context.listInsets.margin,
        8,
      ),
      child: SegmentedControl<StatsRange>(
        size: TonalButtonSize.section,
        stretches: true,
        segments: [
          (StatsRange.last5, l10n.usageLast5Days),
          (StatsRange.last30, l10n.usageRange30),
          (StatsRange.month, l10n.aiUsageRangeMonth),
          (StatsRange.custom, l10n.usageRangeCustom),
        ],
        value: range,
        onChanged: onChanged,
      ),
    );
  }
}

class _CustomRangeFields extends StatelessWidget {
  const _CustomRangeFields({
    required this.from,
    required this.to,
    required this.onFrom,
    required this.onTo,
  });

  final TextEditingController from;
  final TextEditingController to;
  final VoidCallback onFrom;
  final VoidCallback onTo;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: context.listInsets.margin),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: FormRowTextField(
              controller: from,
              hintText: '2026-01-01',
              onFieldSubmitted: (_) => onFrom(),
            ),
          ),
          const Text('–'),
          Expanded(
            child: FormRowTextField(
              controller: to,
              hintText: '2026-01-31',
              onFieldSubmitted: (_) => onTo(),
            ),
          ),
        ],
      ),
    );
  }
}

List<T> _window<T>(
  List<T> daily,
  String Function(T) dateOf,
  StatsRange range,
  TextEditingController from,
  TextEditingController to,
) {
  if (range == StatsRange.custom) {
    final start = DateTime.tryParse(from.text.trim());
    final end = DateTime.tryParse(to.text.trim());
    if (start != null && end != null) {
      return inDateRange(daily, dateOf, start, end);
    }
    return lastDays(daily, 30);
  }
  return lastDays(daily, statsRangeDays(range));
}

/// VPN traffic: today/month, per-node split, daily rows (five by default)
/// only; requests live on the config tab (plan3 item 6).
class VpnTrafficView extends ConsumerStatefulWidget {
  const VpnTrafficView({super.key});

  @override
  ConsumerState<VpnTrafficView> createState() => _VpnTrafficViewState();
}

class _VpnTrafficViewState extends ConsumerState<VpnTrafficView> {
  var _range = StatsRange.last5;
  final _from = TextEditingController();
  final _to = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final notifier = ref.read(xboardProvider.notifier);
    await notifier.init().catchError((Object _) {});
    if (ref.read(xboardProvider).authed) {
      await notifier.refreshVpnUsage().catchError((Object _) {});
    }
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final state = ref.watch(xboardProvider);
    final usage = state.vpnUsage;
    final daily = usage == null
        ? const <XboardVpnUsageDay>[]
        : _window(usage.daily, (day) => day.date, _range, _from, _to);
    return Scaffold(
      title: isPureVpnFlavor ? localizeZh('数据') : l10n.configVpnTraffic,
      iconActions: [
        IconButtonData(
          glyph: AppGlyphs.refresh,
          tooltip: l10n.xboardRefresh,
          onPressed: () => unawaited(_load()),
        ),
      ],
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          StatsRangeBar(
            range: _range,
            onChanged: (range) => setState(() => _range = range),
          ),
          if (_range == StatsRange.custom)
            _CustomRangeFields(
              from: _from,
              to: _to,
              onFrom: () => setState(() {}),
              onTo: () => setState(() {}),
            ),
          generateSection(
            title: l10n.configVpnTraffic,
            items: [
              if (usage == null)
                DecorationListItem(
                  title: _leftTitle(
                    context,
                    state.vpnUsageError ?? l10n.loading,
                  ),
                )
              else ...[
                DecorationListItem(
                  title: _leftTitle(context, l10n.xboardVpnUsageToday),
                  trailing: Text(formatBytes(usage.today)),
                ),
                DecorationListItem(
                  title: _leftTitle(context, l10n.xboardVpnUsageMonth),
                  trailing: Text(formatBytes(usage.month)),
                ),
                DecorationListItem(
                  title: _leftTitle(context, l10n.xboardVpnUsageRemaining),
                  trailing: Text(
                    usage.unlimited
                        ? l10n.xboardVpnUsageUnlimited
                        : formatBytes(usage.remaining ?? 0),
                  ),
                ),
                for (final day in daily.reversed)
                  DecorationListItem(
                    title: _leftTitle(context, day.date),
                    trailing: Text(
                      day.hasSplit
                          ? '↑ ${formatBytes(day.upload ?? 0)}  '
                                '↓ ${formatBytes(day.download ?? 0)}'
                          : formatBytes(day.total),
                    ),
                  ),
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.export),
                  title: _leftTitle(context, l10n.usageExportCsv),
                  onPressed: () => unawaited(
                    dialogs.copy(
                      statsCsv(
                        ['date', 'upload', 'download', 'total'],
                        [
                          for (final day in daily)
                            [day.date, day.upload, day.download, day.total],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (isPureVpnFlavor)
            generateSection(
              title: localizeZh('计费'),
              items: [
                DecorationListItem(
                  title: _leftTitle(
                    context,
                    localizeZh(
                      state.billingState?.isSubscribed == true
                          ? state.billingState!.line('data_billing')
                          : xboardTrafficPriceLine(state.pricing),
                    ),
                  ),
                  subtitle: _leftSubtitle(
                    context,
                    localizeZh(
                      state.billingState?.isSubscribed == true
                          ? state.billingState!.line('data_overage')
                          : '价格只影响新扣费',
                    ),
                  ),
                ),
                ListItem.open(
                  leading: const GlyphIcon(AppGlyphs.exchanges),
                  title: _leftTitle(context, l10n.mineBilling),
                  subtitle: _leftSubtitle(context, localizeZh('扣费流水逐笔可查')),
                  widget: const XboardBillingView(),
                ),
              ],
            ),
          if (state.vpnUsageByNode case final byNode?)
            generateSection(
              title: l10n.xboardNodes,
              items: [
                for (final node in byNode.nodes)
                  DecorationListItem(
                    title: _nodeLine(context, node.name, node.type),
                    trailing: Text(formatBytes(node.total)),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Token usage, same data source as the AI settings data group.
class TokenTrafficView extends StatelessWidget {
  const TokenTrafficView({super.key});

  @override
  Widget build(BuildContext context) => const AiUsageView();
}

/// VPN + AI merged overview for the Me tab.
class OverallUsageView extends ConsumerStatefulWidget {
  const OverallUsageView({super.key});

  @override
  ConsumerState<OverallUsageView> createState() => _OverallUsageViewState();
}

class _OverallUsageViewState extends ConsumerState<OverallUsageView> {
  var _range = StatsRange.last5;
  XboardAiUsageDetail? _ai;
  String? _error;
  final _from = TextEditingController();
  final _to = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final notifier = ref.read(xboardProvider.notifier);
    await notifier.init().catchError((Object _) {});
    if (!ref.read(xboardProvider).authed) return;
    await notifier.refreshVpnUsage().catchError((Object _) {});
    try {
      final detail = await notifier.aiUsageSummary(
        days: math.max(30, statsRangeDays(_range)),
      );
      if (mounted) {
        setState(() {
          _ai = detail;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = userFacingErrorMessage(e, context.appLocalizations),
        );
      }
    }
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final usage = ref.watch(xboardProvider).vpnUsage;
    final vpnDaily = usage == null
        ? const <XboardVpnUsageDay>[]
        : _window(usage.daily, (day) => day.date, _range, _from, _to);
    final aiDaily = _ai == null
        ? const <XboardAiUsageDay>[]
        : _window(_ai!.daily, (day) => day.date, _range, _from, _to);
    final vpnTotal = vpnDaily.fold(0, (sum, day) => sum + day.total);
    final aiTokens = aiDaily.fold(0, (sum, day) => sum + day.totalTokens);
    final aiCost = aiDaily.fold(0, (sum, day) => sum + day.costCents);
    final dates = <String>{
      for (final day in vpnDaily) day.date,
      for (final day in aiDaily) day.date,
    }.toList()..sort();
    final vpnByDate = {for (final day in vpnDaily) day.date: day.total};
    final aiByDate = {for (final day in aiDaily) day.date: day.totalTokens};
    return Scaffold(
      title: l10n.mineOverallUsage,
      iconActions: [
        IconButtonData(
          glyph: AppGlyphs.refresh,
          tooltip: l10n.xboardRefresh,
          onPressed: () => unawaited(_load()),
        ),
      ],
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          StatsRangeBar(
            range: _range,
            onChanged: (range) => setState(() => _range = range),
          ),
          if (_range == StatsRange.custom)
            _CustomRangeFields(
              from: _from,
              to: _to,
              onFrom: () => setState(() {}),
              onTo: () => setState(() {}),
            ),
          generateSection(
            title: l10n.mineOverallUsage,
            items: [
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.dataUsage),
                title: _leftTitle(context, l10n.overallUsageDesc),
                subtitle: _leftSubtitle(
                  context,
                  '${l10n.configVpnTraffic}: ${formatBytes(vpnTotal)} · '
                  'Token: $aiTokens · ${formatCnyCents(aiCost)}',
                ),
              ),
              if (_error != null)
                DecorationListItem(title: _leftTitle(context, _error!)),
              for (final date in dates.reversed)
                DecorationListItem(
                  title: _leftTitle(context, date),
                  subtitle: _leftSubtitle(
                    context,
                    '${l10n.configVpnTraffic} '
                    '${formatBytes(vpnByDate[date] ?? 0)} · '
                    'Token ${aiByDate[date] ?? 0}',
                  ),
                ),
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.export),
                title: _leftTitle(context, l10n.usageExportCsv),
                onPressed: () => unawaited(
                  dialogs.copy(
                    statsCsv(
                      ['date', 'vpn_bytes', 'ai_tokens'],
                      [
                        for (final date in dates)
                          [date, vpnByDate[date] ?? 0, aiByDate[date] ?? 0],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_ai != null && _ai!.byModel.isNotEmpty)
            generateSection(
              title: l10n.aiUsageByModelShare,
              items: [
                for (final slice in _ai!.byModel)
                  DecorationListItem(
                    title: _leftTitle(
                      context,
                      slice.label.isEmpty ? slice.key : slice.label,
                    ),
                    trailing: Text('${slice.sharePercent.toStringAsFixed(1)}%'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
