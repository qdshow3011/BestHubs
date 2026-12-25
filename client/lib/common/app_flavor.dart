const appFlavorName = String.fromEnvironment(
  'APP_FLAVOR',
  defaultValue: 'besthubs',
);

const isPureVpnFlavor = appFlavorName != 'openhubs';

const pureVpnBundleId = 'com.getbesthubs.vpn';
const pureVpnTunnelBundleId = 'com.getbesthubs.vpn.PacketTunnel';
const pureVpnAppGroupId = 'group.com.getbesthubs.vpn';

const sharedAccountNote =
    '同一账号、同一余额、同一权限组与节点在 BestHubs 与 OpenHubs 间共享；'
    '一处充值两处可用，设备上限按账号计算，不按 App 分别计算。';

const connectionExclusionNote =
    '同一时刻系统只能运行一个 VPN 连接。若 OpenHubs 或其他 VPN 正在连接，'
    '在此启动连接将接管并断开原连接；反之亦然。';
