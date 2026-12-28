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
