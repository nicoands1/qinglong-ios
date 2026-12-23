import 'dart:io';

bool _nudged = false;

/// iOS 14+ 的本地网络权限弹窗：只做普通 TCP 连接时，若权限状态被系统记为「已拒绝」，
/// 往往不会再弹窗而是直接 EHOSTUNREACH（errno 65）。
/// 这里主动发两个空 UDP 包（mDNS 组播 224.0.0.251:5353 + 广播 255.255.255.255:5353），
/// 这是 Apple 文档里明确的触发点：首次发组播/广播必弹「允许查找并连接本地网络上的设备」。
/// 已授权或被拒时调用无副作用。
Future<void> nudgeLocalNetworkPermission() async {
  if (_nudged) return;
  _nudged = true;
  if (!Platform.isIOS) return;
  for (final addr in const ['224.0.0.251', '255.255.255.255']) {
    try {
      final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      s.broadcastEnabled = true;
      try {
        s.send(const [0, 0, 0, 0], InternetAddress(addr), 5353);
      } catch (_) {}
      s.close();
    } catch (_) {}
  }
}
