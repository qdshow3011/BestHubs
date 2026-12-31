import 'package:shtong/common/common.dart';
import 'package:shtong/features/xboard/state.dart';
import 'package:shtong/features/xboard/tickets_view.dart';
import 'package:shtong/ui/icons/icons.dart';
import 'package:shtong/views/about.dart';
import 'package:shtong/views/logs.dart';
import 'package:shtong/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'diagnostics.dart';

/// Help (plan3 item 14): client manual plus support; announcements
/// live on their own page, not here.
class HelpView extends StatelessWidget {
  const HelpView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    return Scaffold(
      title: l10n.mineHelp,
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          generateSection(
            items: [
              ListItem.open(
                leading: const GlyphIcon(AppGlyphs.info),
                title: Text(localizeZh('客户端使用手册')),
                widget: const ClientManualView(),
              ),
            ],
          ),
          generateSection(
            title: l10n.xboardAdmin,
            items: [
              ListItem.open(
                leading: const GlyphIcon(AppGlyphs.send),
                title: Text(l10n.xboardTickets),
                widget: const XboardTicketsView(),
              ),
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.radar),
                title: Text(l10n.diagnostics),
                onPressed: () => showDiagnosticsSheet(context),
              ),
              ListItem.open(
                leading: const GlyphIcon(AppGlyphs.logs),
                title: Text(l10n.logs),
                subtitle: Text(localizeZh('微信卡顿等问题时，在日志页菜单导出连接日志')),
                widget: const LogsView(),
              ),
              ListItem.open(
                leading: const GlyphIcon(AppGlyphs.info),
                title: Text(l10n.about),
                widget: const AboutView(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 客户端使用手册全文 (plan3 item 14).
class ClientManualView extends ConsumerWidget {
  const ClientManualView({super.key});

  static const pureSections = <(String, String)>[
    (
      '一、注册与登录',
      '打开 BestHubs 后注册或登录账号，登录后直接进入「连接」页。'
          'BestHubs 账号与余额独立，与其他 App 不共享；在本 App 充值只入 BestHubs 余额；'
          '设备上限按账号计算，不按 App 分别计算。新账号有免费试用流量，'
          '试用用完或到期后充值继续使用，充值到账后试用期即作废，无需重新登录。',
    ),
    (
      '二、连接 VPN',
      '在「连接」页第一行打开开关即可连接，关闭开关即断开；'
          '未连接时第一行只显示「未连接」，连接后显示所选节点、时长与上下行速率。'
          '路由规则可选智能分流（国内直连、境外走节点）、全局代理（全部走节点）或直连。'
          '同一时刻系统只能运行一个 VPN 连接：若 OpenHubs 或其他 VPN 正在连接，'
          '在此启动将接管并断开原连接，反之亦然。',
    ),
    (
      '三、场景优选与选择节点',
      '启动页只选场景、不显示节点，节点按场景自动优选；场景优选可选普通跨境、办公社交或AI应用，会自动挑当前场景最合适的节点并验证连通；AI应用场景只保留能经节点连通美国顶级大模型服务的节点。'
          '首页只显示支持当前场景的节点，按延迟从短到长排列，不支持的节点隐藏不展示，换场景后按新场景展现并排序（探测结果缓存2小时）；选中的节点打勾。'
          '点任意节点即手工指定，手工选择优先，场景优选不会擅自改掉手工节点；'
          '可用搜索框按名称或地区过滤，点节点行右侧图标可查看或编辑节点。'
          '「连通性测试」会逐步测所选节点延迟与境外域名连通，结果以一段话呈现。',
    ),
    (
      '四、我的、规则与流量',
      '「我的」页有账号、充值、账单、邀请、奖励中心、订阅、公告、帮助与设置，'
          '以及规则、测试规则、规则集、配置、请求、资源与 VPN 流量统计。'
          '流量以客户端统计为源，按日期与按节点两种口径一致；'
          '计费口径见本手册首段「当前计费」。',
    ),
    (
      '五、充值与计费',
      '在「我的—充值」充值，'
          '手机端可选微信支付或支付宝支付（跳转支付 App，'
          '支付后自动返回刷新）；充值推荐按套餐年费 ¥240/¥456/¥840，'
          '自定义金额不限额；'
          '余额不足时及时充值，以免连接中断。'
          'BestHubs 为内测产品：注册试用与邀请奖励（终身上限 20 人）在'
          '「我的—奖励中心」查看，只发赠送天数与流量，好友充值不分成。'
          '年订阅按年扣费在「我的—订阅」开通：基础年费 ¥240·每月50GB、'
          '标准年费 ¥456·每月100GB、重度年费 ¥840·每月200GB，超额 ¥0.80/GB；'
          '升档立即补差价、降档续订时生效，取消按规则退款。',
    ),
    (
      '六、公告与帮助',
      '公告在「我的—公告」查看，列表只显示标题与发布时间，点开看全文。'
          '遇到问题先看本手册，再用帮助页的「一键诊断」，或在「我的—帮助—工单」提交工单，客服回复后在工单详情查看并可追问。',
    ),
  ];

  static const _sections = <(String, String)>[
    (
      '一、注册与登录',
      '打开客户端后注册或登录账号。登录后直接进入首页；新账号有免费试用，试用期只能使用 VPN，充值到账后 VPN 与 AI 全部开通，试用期即作废，无需重新登录。',
    ),
    (
      '二、连接 VPN',
      '点底部「联网」打开连接开关即可连接。联网页顶部可做节点连通与连通性测试；场景优选会自动挑当前场景最合适的节点，选中的节点前会打勾。须 VPN 的模型或应用会自动选有效节点连接，手工选节点后按手工节点走。',
    ),
    (
      '三、选择节点',
      '联网页节点列表不按地区分组，全部平铺，按延迟从低到高排序，收藏与最近使用的靠前；地区、倍率、在线状态和延迟都在节点行内。点任意节点即切换，勾随之移动；可用搜索框按名称或地区过滤。',
    ),
    (
      '四、首页与应用',
      '打开 APP 默认进「首页」AI 对话，直接提问即可；需要最新信息时自动联网检索，答复带出处，输入框旁可开关联网。试用期对话不展示，页面小字提示 Token 锁定并给充值入口。点底部「应用」是应用列表，可搜索，点任意应用直接进入。',
    ),
    (
      '五、我的与规则',
      '「我的」页有账号、充值、规则与分流、请求、资源，以及 VPN 统计和 Token 统计：VPN 统计看流量，Token 统计看用量与费用。',
    ),
    (
      '六、AI模型配置与密钥',
      '在「我的—AI模型配置」顶部管理密钥：新增密钥时应用名称自动生成（BH 打头，可改），可用模型在下拉里选全部或指定模型；密钥清单随时可查看并复制完整密钥，可启用、停用、编辑、删除。Base URL 与默认模型也在该区，复制后填到其他应用即可接入。默认模型自动选最便宜的，点任意模型可手工设为默认，也可一键恢复最便宜。',
    ),
    (
      '七、充值与计费',
      '按量扣费：VPN 流量与 Token 用量分别计费，从余额扣除。在「我的—充值」充值，推荐按套餐年费 ¥240/¥456/¥840，自定义金额不限额；余额不足时及时充值，以免连接或对话中断。',
    ),
    (
      '八、公告与帮助',
      '公告在「我的—公告」查看，列表只显示标题与发布时间，点开看全文，未读有红点。遇到问题先看本手册，再用帮助页的「一键诊断」，或在「我的—工单」提交工单，客服回复后在工单详情查看并可追问。',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billing = ref.watch(xboardProvider).billingState;
    final helpFirst = billing?.line('help_first') ?? '';
    return Scaffold(
      title: localizeZh('客户端使用手册'),
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          if (helpFirst.isNotEmpty)
            generateSection(
              title: localizeZh('当前计费'),
              items: [DecorationListItem(title: Text(localizeZh(helpFirst)))],
            ),
          for (final (title, body)
              in isPureVpnFlavor ? pureSections : _sections)
            generateSection(
              title: localizeZh(title),
              items: [DecorationListItem(title: Text(localizeZh(body)))],
            ),
        ],
      ),
    );
  }
}
