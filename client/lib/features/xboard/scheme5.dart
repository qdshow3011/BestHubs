// 方案5（v0.2.45）纯逻辑：官网更新检查、官方域名下载重试、
// 同步失败明示、traffic.reset 跳过。UI/网络层只调用不重写口径。

/// 官方域名顺序：api2（APP 放行域）优先，aaa/www/裸域随后。
const scheme5OfficialHosts = [
  'api2.getbesthubs.com',
  'aaa.getbesthubs.com',
  'www.getbesthubs.com',
  'getbesthubs.com',
];

/// 官网 latest.json 拉取顺序（api2 优先）。
List<String> latestJsonUrls() => [
  for (final host in scheme5OfficialHosts)
    'https://$host/downloads/latest.json',
];

/// 官方域名下载候选：api2 优先，其余官方域名随后；
/// 非官方 URL 只回自身（可能带 token，不换域名）。
List<String> scheme5FallbackUrls(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !scheme5OfficialHosts.contains(uri.host)) return [url];
  return [
    for (final host in scheme5OfficialHosts) uri.replace(host: host).toString(),
  ];
}

/// 可换域名重试的 HTTP 状态：暂停/网关类预期状态，不是裁决。
bool isRetryableHttpStatus(int? status) =>
    status == 502 || status == 503 || status == 504;

/// 同步失败页面明示（不弹窗）：连接不上与服务端异常分开说，
/// 一律明示已保留上次数据；不带堆栈/原始异常串。
String syncFailureNotice(Object? error) {
  final text = '$error';
  if (text.contains('connectionError') ||
      text.contains('connectionTimeout') ||
      text.contains('SocketException') ||
      text.contains('Failed host lookup')) {
    return '同步失败：网络连接不上服务器，已保留上次数据，点按重试';
  }
  if (text.contains('503') || text.contains('502') || text.contains('504')) {
    return '同步失败：服务器暂时不可用，已保留上次数据，点按重试';
  }
  return '同步失败：已保留上次数据，点按重试';
}

/// traffic.reset 只在核心连接时发；未连接是预期状态，跳过不记 failed。
bool shouldResetCoreTraffic({required bool coreConnected}) => coreConnected;

/// 启动页手工选场景后自动链是否还可继续：手工即取消。
bool autoChainMayContinue({required bool manualSceneChosen}) =>
    !manualSceneChosen;
