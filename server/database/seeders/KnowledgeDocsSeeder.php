<?php

namespace Database\Seeders;

use App\Models\Knowledge;
use Illuminate\Database\Seeder;

/**
 * BestHubs 使用文档（纯 VPN）写入原生知识库 v2_knowledge。
 * BestHubs 与其他 App 全分离：独立账号、独立余额，只做 VPN 连接。
 * 单一数据源：个人中心「使用文档」页与管理后台「知识库管理」读同一张表。
 * 幂等：按 (language, category, title) updateOrCreate，重跑不重复；
 * 旧口径文档（AI 大模型教程等）在 run() 中删除，避免残留。
 */
class KnowledgeDocsSeeder extends Seeder
{
    public function run(): void
    {
        $docs = [
            [
                'sort' => 1,
                'title' => '使用文档',
                'body' => <<<'HTML'
<h3>BestHubs 是什么</h3>
<p>BestHubs 是<strong>纯 VPN</strong>，只做连接：一键连接、智能分流、场景优选、连通性测试，打开即连。账号与余额独立，与其他 App 不共享；在本 App 充值只入 BestHubs 余额。</p>
<p>新用户免费试用 <strong>10GB / 7 天</strong>，注册即开通全部节点；之后按流量计费，<strong>VPN 每 GB 流量只需人民币 0.35 元</strong>（× 节点倍率），用多少计多少，无月租、无年费、无自动续费。充值不限额，任意金额可充，建议单次 ¥300 以上；满 ¥600 赠 1%、满 ¥900 赠 2% 赠送账户余额。</p>
<p>适用系统：Windows、macOS、Android（安装包在官网首页下载区）。iOS 版经 Apple TestFlight 分发，暂未上架 App Store：登录个人中心联系客服，提供 Apple ID 邮箱申请邀请，审核后用 TestFlight App 安装。</p>
<h3>教程目录</h3>
<ol>
<li><strong>快速上手</strong>：注册、下载、连接、充值，四步用起来。</li>
<li><strong>VPN 使用教程</strong>：下载安装、节点选择、场景优选、三种路由模式、连通性测试。</li>
<li><strong>余额与按量扣费</strong>：¥0.35/GB、充值不限额、赠送账户余额、邀请好友、账单。</li>
<li><strong>常见问题与捷径</strong>：连不上、充值未到账、试用用完，先看这里。</li>
<li><strong>客户端使用手册 / 个人中心使用手册</strong>：完整操作说明。</li>
</ol>
<p>常用入口：<a href="/dashboard">个人中心</a>（余额与充值、账单、邀请好友、公告、使用文档、VPN 状态与流量都在左侧栏）。</p>
HTML,
            ],
            [
                'sort' => 2,
                'title' => '快速上手',
                'body' => <<<'HTML'
<h3>四步用起来</h3>
<ol>
<li><strong>注册账号</strong>：打开个人中心 <a href="https://aaa.getbesthubs.com/" target="_blank" rel="noopener">aaa.getbesthubs.com</a>，注册只需邮箱与密码；有邀请码可在注册时填写（可选）。注册即开通全部节点与 10GB / 7 天免费试用。</li>
<li><strong>下载客户端</strong>：官网首页下载区按系统选安装包——Windows（安装版 / 便携版）、macOS（Intel / Apple 芯片）、Android（APK 侧载安装，优先 arm64）。iOS 版经 TestFlight 邀请安装，官网暂不提供直接下载。</li>
<li><strong>连接</strong>：打开客户端登录，选节点或用场景优选（普通跨境 / 办公社交），打开连接开关即可；默认智能分流，国内直连、境外走节点。未连接时只显示「未连接」，以真实连接状态为准。</li>
<li><strong>充值</strong>：试用用完或到期后充值继续使用。充值不限额，任意金额可充，建议单次 ¥300 以上；满 ¥600 赠 1%、满 ¥900 赠 2% 赠送账户余额。在客户端「我的—余额充值」或个人中心「余额与充值」完成，支付方式以页面实际显示为准。</li>
</ol>
<p>计费顺序：先扣试用额度，再扣邀请额度，最后扣账户余额。余额大于 0 即可连接，用完自动暂停，充值后立即恢复。</p>
HTML,
            ],
            [
                'sort' => 3,
                'title' => 'VPN 使用教程',
                'body' => <<<'HTML'
<h3>下载与安装</h3>
<ul>
<li><strong>Windows</strong>：官网下载安装版（setup.exe）或便携版（portable.zip），安装后在客户端登录 BestHubs 账号。</li>
<li><strong>macOS</strong>：按芯片选 Intel（amd64）或 Apple 芯片（arm64）DMG，拖入应用程序后打开登录。</li>
<li><strong>Android 手机 / PAD</strong>：下载 APK 侧载安装（允许安装未知应用），优先选 arm64 包；登录后即可连接。</li>
<li><strong>iPhone / iPad</strong>：iOS 版经 Apple TestFlight 分发，暂未上架 App Store；登录个人中心联系客服，提供 Apple ID 邮箱申请邀请，审核后用 TestFlight App 安装。</li>
</ul>
<h3>连接与节点选择</h3>
<ol>
<li>连接页打开开关即启动连接，关闭开关即取消；连接后显示所选节点、时长与上下行速率。</li>
<li>节点列表按延迟从低到高排序，选中节点钉住位置并打勾；点任意节点即手工指定，手工选择优先。可用搜索框按名称或地区过滤。</li>
<li>场景优选可选普通跨境或办公社交，自动挑当前场景最合适的节点并验证连通；「连通性测试」逐步测节点延迟与境外域名连通。</li>
</ol>
<h3>三种路由模式</h3>
<ul>
<li><strong>智能分流</strong>（默认）：国内直连、境外走节点，最省流量，日常推荐。</li>
<li><strong>全局代理</strong>：全部流量走节点，适合需要全程境外 IP 的场景。</li>
<li><strong>直连</strong>：全部直连，不走节点。</li>
</ul>
<h3>流量统计</h3>
<p>流量以客户端统计为源，按日期与按节点两种口径一致；用量统计范围直接平铺选择（近5天 / 近30天 / 本月 / 自定义），默认近5天。节点列表长时间没变时，手动同步一次即可。</p>
<p>连不上时先排查：试用或余额状态；换一个节点再试；把模式切到全局代理试一次；仍不行运行客户端「一键诊断」，或到个人中心「账单」确认余额与扣费。</p>
HTML,
            ],
            [
                'sort' => 5,
                'title' => '余额与按量扣费',
                'body' => <<<'HTML'
<h3>按量扣费</h3>
<p>BestHubs 只按 VPN 流量计费：<strong>标准节点 ¥0.35/GB</strong>（上行+下行合计）× 节点倍率，从 BestHubs 独立余额扣除，用多少扣多少。无月租、无年费、无自动续费。计费顺序：先扣试用额度，再扣邀请额度，最后扣账户余额。</p>
<h3>充值</h3>
<p>充值<strong>不限额</strong>，任意金额可充，建议单次 ¥300 以上；<strong>满 ¥600 赠 1%、满 ¥900 赠 2% 赠送账户余额</strong>。在客户端「我的—余额充值」或个人中心「余额与充值」完成，支付方式以页面实际显示为准；付款后余额自动刷新。充值余额仅用于 BestHubs 流量扣费，不可提现、不可转让。</p>
<h3>赠送账户余额与邀请好友</h3>
<p>赠送账户余额可抵流量费，不可提现、不可转让，有效期以系统显示为准。好友经你的邀请注册并首次连接成功，你与好友各得 5GB 流量额度；好友充值等邀请奖励以赠送账户余额发放，入 BestHubs 独立余额，比例与记录以「邀请好友」页实际显示为准，逐笔可查。自邀（同设备、同支付账户）不发放赠送；退款或拒付会按比例扣回已发赠送账户余额。</p>
<h3>查账</h3>
<p>「余额与充值」看当前余额与最近流水；「账单」按余额流水、充值订单、VPN 流量分类查看，逐笔可查。余额大于 0 即可连接，用完自动暂停，充值后立即恢复。</p>
HTML,
            ],
            [
                'sort' => 6,
                'title' => '常见问题与捷径',
                'body' => <<<'HTML'
<h3>常见问题</h3>
<ul>
<li><strong>连不上 VPN？</strong>先看试用或余额状态；换一个节点；模式切到全局代理试一次；仍不行运行客户端「一键诊断」。</li>
<li><strong>节点延迟高？</strong>节点列表按延迟排序，挑延迟低的；或用场景优选自动挑节点并验证连通。</li>
<li><strong>iOS 版怎么装？</strong>iOS 版经 Apple TestFlight 分发，暂未上架 App Store：登录个人中心联系客服，提供 Apple ID 邮箱申请邀请，审核后用 TestFlight App 安装。</li>
<li><strong>试用用完了？</strong>充值任意金额即可继续（建议单次 ¥300 以上，满 ¥600 赠 1%、满 ¥900 赠 2% 赠送账户余额），余额大于 0 立即恢复连接。</li>
<li><strong>充值成功但余额没变？</strong>刷新「余额与充值」页，等 1 分钟内自动确认到账；「账单」的充值订单里该笔应为已支付；仍无变化时记下订单号联系客服核对。</li>
<li><strong>支付失败？</strong>看充值订单状态与提示，付款时不要中途关闭页面；重新下单时确认金额与支付方式以页面实际显示为准。</li>
<li><strong>余额和别的 App 通用吗？</strong>不通用。BestHubs 账号与余额独立，与其他 App 不共享；在本 App 充值只入 BestHubs 余额。</li>
</ul>
<h3>捷径：常用入口</h3>
<p><a href="/dashboard">个人中心</a>左侧栏：余额与充值、账单、邀请好友、公告、使用文档、VPN 状态与流量、账号设置。</p>
<p>官网与下载：<a href="https://getbesthubs.com/" target="_blank" rel="noopener">getbesthubs.com</a>；个人中心：<a href="https://aaa.getbesthubs.com/" target="_blank" rel="noopener">aaa.getbesthubs.com</a>。用量统计范围直接平铺选择（近5天 / 近30天 / 本月 / 自定义），默认近5天。</p>
HTML,
            ],
        ];

        // 旧口径文档删除，避免个人中心残留（简繁两版）。
        Knowledge::whereIn('title', [
            '商店与余额', 'AI 大模型教程', '应用列表与权限组',
            'BestHubs 快速上手（纯 VPN）',
            'AI 大模型教程', '應用列表與權限組', 'BestHubs 快速上手（純 VPN）',
            '管理后台使用手册', '管理後臺使用手冊',
        ])->delete();

        $now = time();
        foreach ($docs as $doc) {
            Knowledge::updateOrCreate(
                ['language' => 'zh-CN', 'category' => '使用文档', 'title' => $doc['title']],
                [
                    'body' => $doc['body'],
                    'sort' => $doc['sort'],
                    'show' => true,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]
            );
        }
    }
}
