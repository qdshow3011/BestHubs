import 'dart:async';

import 'package:shtong/common/common.dart';
import 'package:shtong/features/fixed_node/logic.dart';
import 'package:shtong/features/fixed_node/state.dart';
import 'package:shtong/features/form/form.dart';
import 'package:shtong/features/quick_connect/state.dart';
import 'package:shtong/providers/providers.dart';
import 'package:shtong/ui/icons/icons.dart';
import 'package:shtong/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 固定节点设置：账号类应用走锁定节点（固定出口），其他流量自动选优；
/// 节点挂了自动切同组备用并告警。文案只讲固定出口、登录更稳定，
/// 不承诺防封号。
class FixedNodeSheet extends ConsumerStatefulWidget {
  const FixedNodeSheet({super.key});

  @override
  ConsumerState<FixedNodeSheet> createState() => _FixedNodeSheetState();
}

class _FixedNodeSheetState extends ConsumerState<FixedNodeSheet> {
  final _domain = TextEditingController();

  @override
  void dispose() {
    _domain.dispose();
    super.dispose();
  }

  void _apply() {
    unawaited(ref.read(setupActionProvider.notifier).applyProfile(force: true));
  }

  void _toggle(bool value) {
    ref.read(fixedNodeProvider.notifier).setEnabled(value);
    dialogs.showBanner(localizeZh(fixedNodeSwitchWarning));
    _apply();
  }

  void _lockCurrent() {
    final focused = ref.read(focusedNodeProvider);
    if (focused == null || focused.isEmpty) {
      dialogs.showBanner(
        localizeZh('先在节点列表选一个节点，再锁定'),
        level: BannerLevel.error,
      );
      return;
    }
    ref.read(fixedNodeProvider.notifier).lockNode(focused);
    dialogs.showBanner(localizeZh('已锁定固定节点：$focused'));
    _apply();
  }

  void _addDomain() {
    final domain = normalizeAccountDomain(_domain.text);
    if (domain == null) {
      dialogs.showBanner(
        localizeZh('域名格式不对，例如 example.com'),
        level: BannerLevel.error,
      );
      return;
    }
    ref.read(fixedNodeProvider.notifier).addDomain(domain);
    _domain.clear();
    _apply();
  }

  @override
  Widget build(BuildContext context) {
    final setting = ref.watch(fixedNodeProvider);
    final focused = ref.watch(focusedNodeProvider);
    return ListView(
      shrinkWrap: true,
      padding: context.listInsets.page().copyWith(top: 12, bottom: 20),
      children: [
        generateSection(
          title: localizeZh('固定节点'),
          items: [
            ListItem.toggle(
              leading: const GlyphIcon(AppGlyphs.target),
              title: Text(localizeZh('账号类应用走固定节点')),
              subtitle: Text(
                localizeZh(
                  setting.active
                      ? '已锁定 ${setting.nodeName} · $fixedNodeTagline'
                      : setting.enabled
                      ? '选好节点后自动锁定 · $fixedNodeTagline'
                      : '已关闭，全部流量自动选优',
                ),
              ),
              value: setting.enabled,
              onChanged: _toggle,
            ),
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.checkCircle),
              title: Text(localizeZh('锁定当前节点')),
              subtitle: Text(
                localizeZh(
                  focused == null || focused.isEmpty
                      ? '尚未选节点'
                      : '当前节点 $focused，点按锁定为固定出口',
                ),
              ),
              onPressed: _lockCurrent,
            ),
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.info),
              title: Text(
                localizeZh(
                  '节点挂了会自动切到同组备用节点并提示出口 IP 已变化；'
                  '恢复后不会擅自切回，可在这里重新锁定。',
                ),
              ),
            ),
          ],
        ),
        generateSection(
          title: localizeZh('账号类域名'),
          items: [
            FormRow(
              title: localizeZh('添加域名'),
              trailing: FormRowTextField(
                controller: _domain,
                hintText: 'example.com',
                autocorrect: false,
                onFieldSubmitted: (_) => _addDomain(),
              ),
            ),
            for (final domain in setting.domains)
              DecorationListItem(
                title: Text(domain),
                subtitle: Text(
                  localizeZh(
                    presetAccountDomains.contains(domain) ? '预置' : '自定义',
                  ),
                ),
                trailing: const GlyphIcon(AppGlyphs.warning),
                onPressed: () {
                  ref.read(fixedNodeProvider.notifier).removeDomain(domain);
                  _apply();
                },
              ),
          ],
        ),
      ],
    );
  }
}
