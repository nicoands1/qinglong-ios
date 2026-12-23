import 'dart:io';

import 'package:flutter/services.dart';

const MethodChannel _ch = MethodChannel('qlclient/net');

bool _asked = false;

/// 走原生 NWConnection + NWBrowser(path: ios_patch/AppDelegate.swift):
/// 第一步：起一个 mDNS 组播浏览，强制触发 iOS「允许查找并连接本地网络上的设备」弹窗；
/// 第二步：用 NWConnection 直连目标 host:port，拿到 ready 说明权限已放行且端口可达。
/// 返回 true = 权限已允许且 TCP 能连上；false = 被拒 / 不可达 / 超时。
Future<bool> probeLocalNetwork(String host, int port) async {
  _asked = true;
  try {
    final ok = await _ch.invokeMethod<bool>('probeTcp', {'host': host, 'port': port});
    return ok ?? false;
  } catch (_) {
    // 没有原生通道的构建：退回 UDP 组播触发 + Dart Socket 探测
    await _udpNudge();
    try {
      final s = await Socket.connect(host, port, timeout: const Duration(seconds: 4));
      s.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }
}

Future<void> openAppSettings() async {
  try {
    await _ch.invokeMethod('openAppSettings');
  } catch (_) {}
}

/// 启动 / 进入登录页时调用一次：确保授权弹窗出现（已允许或已拒绝时无副作用）。
Future<void> nudgeLocalNetworkPermission() async {
  if (_asked) return;
  _asked = true;
  if (Platform.isIOS) {
    try {
      await _ch.invokeMethod<bool>('requestLocalNetwork');
      return;
    } catch (_) {}
  }
  await _udpNudge();
}

/// 纯 Dart 的兜底触发：mDNS 组播 + 广播空 UDP 包。
Future<void> _udpNudge() async {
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
