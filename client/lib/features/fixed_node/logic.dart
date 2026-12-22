import 'dart:convert';

const fixedNodeGroupName = '固定节点';

const fixedNodeOverlayKey = 'x-fixed-node';

const fixedNodeHealthUrl = 'http://www.gstatic.com/generate_204';
const fixedNodeHealthInterval = 60;
const fixedNodeMaxBackups = 5;

const fixedNodeTagline = '固定出口，账号登录更稳定';
const fixedNodeSwitchWarning = '切换模式后出口 IP 将变化，账号类应用可能需要重新验证';
const fixedNodeFailoverWarning = '固定节点已切换到备用节点，出口 IP 已变化';
const fixedNodeHighDelayHint = '延迟偏高，仅提示不切换';
const fixedNodeHighDelayMs = 800;

bool fixedNodeDelayIsHigh(int? delayMs) =>
    delayMs != null && delayMs > fixedNodeHighDelayMs;

const presetAccountDomains = <String>[
  'x.com',
  'twitter.com',
  'chatgpt.com',
  'openai.com',
  'claude.ai',
  'anthropic.com',
  'accounts.google.com',
  'mail.google.com',
  'outlook.com',
  'hotmail.com',
  'live.com',
  'paypal.com',
  'wise.com',
  'binance.com',
  'coinbase.com',
  'okx.com',
  'bybit.com',
  'github.com',
  'id.apple.com',
  'icloud.com',
  'telegram.org',
  'whatsapp.com',
  'facebook.com',
  'instagram.com',
  'linkedin.com',
];

class FixedNodeSetting {
  const FixedNodeSetting({
    this.enabled = true,
    this.nodeName,
    this.customDomains = const [],
    this.removedDomains = const [],
  });

  final bool enabled;
  final String? nodeName;
  final List<String> customDomains;
  final List<String> removedDomains;

  bool get active => enabled && (nodeName?.isNotEmpty ?? false);

  List<String> get domains {
    final removed = removedDomains.toSet();
    final seen = <String>{};
    return [
      for (final domain in [...presetAccountDomains, ...customDomains])
        if (!removed.contains(domain) && seen.add(domain)) domain,
    ];
  }

  FixedNodeSetting copyWith({
    bool? enabled,
    String? nodeName,
    bool clearNode = false,
    List<String>? customDomains,
    List<String>? removedDomains,
  }) => FixedNodeSetting(
    enabled: enabled ?? this.enabled,
    nodeName: clearNode ? null : nodeName ?? this.nodeName,
    customDomains: customDomains ?? this.customDomains,
    removedDomains: removedDomains ?? this.removedDomains,
  );

  String encode() => json.encode({
    'enabled': enabled,
    'nodeName': nodeName,
    'customDomains': customDomains,
    'removedDomains': removedDomains,
  });

  static FixedNodeSetting decode(String? raw) {
    if (raw == null || raw.isEmpty) return const FixedNodeSetting();
    try {
      final map = json.decode(raw);
      if (map is! Map) return const FixedNodeSetting();
      List<String> strings(Object? value) => value is List
          ? [
              for (final item in value)
                if (item is String && item.isNotEmpty) item,
            ]
          : const [];
      return FixedNodeSetting(
        enabled: map['enabled'] != false,
        nodeName:
            map['nodeName'] is String && (map['nodeName'] as String).isNotEmpty
            ? map['nodeName'] as String
            : null,
        customDomains: strings(map['customDomains']),
        removedDomains: strings(map['removedDomains']),
      );
    } catch (_) {
      return const FixedNodeSetting();
    }
  }
}

String? normalizeAccountDomain(String input) {
  var domain = input.trim().toLowerCase();
  domain = domain.replaceFirst(RegExp(r'^https?://'), '');
  domain = domain.split('/').first.split(':').first;
  if (domain.startsWith('*.')) domain = domain.substring(2);
  if (domain.startsWith('.')) domain = domain.substring(1);
  final valid = RegExp(
    r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$',
  ).hasMatch(domain);
  return valid ? domain : null;
}

List<String> fixedNodeRules(List<String> domains) => [
  for (final domain in domains) 'DOMAIN-SUFFIX,$domain,$fixedNodeGroupName',
];

Map<String, dynamic> fixedNodeGroupDefinition(
  String nodeName,
  List<String> backups,
) => {
  'name': fixedNodeGroupName,
  'type': 'fallback',
  'proxies': [nodeName, ...backups],
  'url': fixedNodeHealthUrl,
  'interval': fixedNodeHealthInterval,
  'lazy': false,
};

Map<String, dynamic> fixedNodeOverlay(
  String nodeName,
  List<String> backups,
  List<String> domains,
) => {'node': nodeName, 'backups': backups, 'domains': domains};

List<String> fixedNodeBackups(
  Iterable<Iterable<String>> groupMembers,
  String nodeName,
) {
  for (final members in groupMembers) {
    final names = members.toList();
    if (!names.contains(nodeName)) continue;
    return [
      for (final name in names)
        if (name != nodeName && name.isNotEmpty) name,
    ].take(fixedNodeMaxBackups).toList();
  }
  return const [];
}

class FixedNodeFailoverTracker {
  String? _locked;
  var _warned = false;

  bool update({
    required bool enabled,
    required String? lockedNode,
    required String? currentExit,
  }) {
    if (!enabled || lockedNode == null || lockedNode.isEmpty) {
      _locked = lockedNode;
      _warned = false;
      return false;
    }
    if (_locked != lockedNode) {
      _locked = lockedNode;
      _warned = false;
    }
    if (currentExit == null || currentExit.isEmpty) return false;
    if (currentExit == lockedNode) {
      _warned = false;
      return false;
    }
    if (_warned) return false;
    _warned = true;
    return true;
  }
}
