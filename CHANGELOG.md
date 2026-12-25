# Changelog / 版本说明

Release builds are distributed through the official website only.
This file records version notes in the repository; no installers are
attached to GitHub Releases.

发行版只通过官网分发。本文件在仓库内记录版本说明，
GitHub Release 不挂安装包。

## 0.2.20 (build 2026110471) — 2026-12-25

- Removed the fixed-node mode entirely: no account-domain routing
  injection, no first-pick auto-lock, no failover-to-backup alert and
  no fixed-node entry or settings; manual node selection and
  auto-best selection work as before. The data page now shows all
  four ranges （近5天/近30天/本月/自定义） flat with no more-queries
  fold. The in-app privacy-and-data disclosure page, its Mine entry
  and the manual chapter are removed. Real-device verification
  pending.
- 整体取消固定节点：删除账号域名分流注入、首次选节点自动锁定、
  切备用告警与固定节点入口/设置，恢复手动选节点与自动选优。
  数据页近5天/近30天/本月/自定义四范围平铺，取消「更多查询」
  折叠。App 内隐私与数据明示入口、页面与手册章节全删。
  真机验证待确认。

## 0.2.19 (build 2026110470) — 2026-12-24

- Fixed balance recharge: payment methods parse the panel's
  `{methods, channels, pricing}` object (older bare list still
  works), tiers and the suggested amount come from server pricing,
  custom amounts accept any positive value, and no handling fee is
  shown that is not charged. QR payments (type 0) stay in-app
  showing the code; redirect payments (type 1) jump out with a
  copy-link fallback and a launch-failure notice. Returning to the
  app and a short poll check the order automatically; cancelled
  orders are shown as cancelled. Tapping recharge while signed out
  guides to login. Real-device verification pending.
- 修复余额充值：支付方式解析面板 `{methods, channels, pricing}`
  对象（兼容旧数组形状），档位与建议金额按服务端 pricing 下发，
  自定义金额任意正数，不再展示未收取的手续费。扫码支付
  （type 0）留在应用内展示二维码，跳转支付（type 1）外跳并提供
  复制链接与打开失败提示。回前台自动查单并短轮询，已取消订单
  显示已取消。未登录点充值引导登录。真机验证待确认。

## 0.2.18 (build 2026110469) — 2026-12-22

- Fixed-node mode: after a failover the backup becomes the locked
  node, so recovery of the old node never switches the exit back
  on its own; re-lock by hand to return. High delay on the locked
  node now shows a hint on the home row and never switches.
  Real-device verification pending.
- 固定节点模式：切备用后备用节点即成为锁定节点，原节点恢复不会
  自行切回出口，需手动重新锁定；锁定节点延迟偏高时首页只提示
  不切换。真机验证待确认。

## 0.2.17 (build 2026110468) — 2026-12-22

- New: fixed-node mode. Account-class domains (X, ChatGPT, mail,
  payment, exchanges and more, editable) always exit through one
  locked node for a stable exit IP; everything else keeps automatic
  selection. The locked node heads a fallback group with same-group
  backups: if it dies, account traffic fails over to a backup and
  the app warns that the exit IP changed. New users default to
  fixed mode; the first node pick locks itself.
- 新增：固定节点模式。账号类域名（X、ChatGPT、邮箱、支付、交易所
  等，可增删）始终走一个锁定节点，出口 IP 稳定；其他流量保持
  自动选优。锁定节点带同组备用：节点挂了自动切备用并提示出口
  IP 已变化。新用户默认固定模式，首次选节点自动锁定。
- Status: on-device verification pending. / 真机验证待确认。

## 0.2.16 (build 2026110467) — 2026-12-20

- Fix: Android home connect switch now actually starts the VPN.
  It only flipped the VPN setting (already on by default) and
  returned, so on a fresh install nothing ever started; iOS took
  the start path and connected. Connecting now forces the VPN
  setting on and starts the run, and the start hands the native
  service the current VPN options before starting it.
- 修复：安卓首页连接开关现在真正启动 VPN。此前它只切换 VPN
  设置（默认已开）就返回，全新安装时什么都不会启动；iOS 走
  启动路径所以正常。连接时先强制打开 VPN 设置再启动运行，
  启动前把当前 VPN 选项同步给原生服务。
- Status: on-device verification pending. / 真机验证待确认。

## 0.2.15 (build 2026110466) — 2026-12-18

- Fix: VPN no longer stalls other iOS apps — DNS respect-rules,
  sniffing, QUIC reject, MTU 1280 (IPv6 black-hole and overseas-DNS
  timeout root causes addressed).
- 修复：VPN 打开时其他 App 连不上/变慢——DNS 遵循规则、流量
  嗅探、QUIC 拒绝、MTU 1280（IPv6 黑洞与境外 DNS 超时根因）。
- Status: uploaded for internal trial; on-device verification of
  the stall fix is still pending. / 已上传内部试用；该修复的
  真机验证仍待确认。

## 0.2.15 (build 2026110465) — 2026-12-17

- Pure-VPN BestHubs split out as its own app and repository:
  four menus (Home / Config / Data / Mine), no AI entry points.
- 纯 VPN 版 BestHubs 独立成 App 与仓库：四菜单
  （首页 / 配置 / 数据 / 我的），无 AI 入口。
- Config tab restored; profiles entry renamed to "Import nodes".
- 配置页恢复；订阅入口改名「导入节点」。
- Source snapshot sanitized for personal identifiers and server
  addresses before publication. / 源码发布前已净化个人标识与
  服务器地址。

## Earlier

BestHubs was previously developed inside a combined client.
Versions before 0.2.15 belong to that lineage and are not listed
here.

BestHubs 此前在合并版客户端中开发，0.2.15 之前的版本属于
该谱系，不在此列。
