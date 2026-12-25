const appFlavorName = String.fromEnvironment(
  'APP_FLAVOR',
  defaultValue: 'besthubs',
);

const isPureVpnFlavor = appFlavorName != 'openhubs';

const pureVpnBundleId = 'com.getbesthubs.vpn';
const pureVpnTunnelBundleId = 'com.getbesthubs.vpn.PacketTunnel';
const pureVpnAppGroupId = 'group.com.getbesthubs.vpn';

const sharedAccountNote =
    'BestHubs 账号与余额独立，与其他 App 不共享；'
    '在本 App 充值只入 BestHubs 余额，设备上限按账号计算。';

const connectionExclusionNote =
    '同一时刻系统只能运行一个 VPN 连接。若 OpenHubs 或其他 VPN 正在连接，'
    '在此启动连接将接管并断开原连接；反之亦然。';
