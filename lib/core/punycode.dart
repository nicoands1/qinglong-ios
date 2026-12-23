/// 极简 IDNA/punycode 编码：把中文域名（如 我的面板.中国）转成 xn-- 形式。
/// 青龙面板后端 Node 侧按 ASCII 主机名校验，客户端 http 库不会自动转，
/// 不转会导致「中文域名登录失败」（luckxine/qinglong-app 的已知 FAQ）。
library;

bool isAsciiHost(String host) {
  for (final c in host.codeUnits) {
    if (c > 0x7f) return false;
  }
  return true;
}

/// 对整个域名逐标签做 punycode。
String toAsciiDomain(String host) {
  if (host.isEmpty || isAsciiHost(host)) return host;
  final labels = host.split('.');
  final out = <String>[];
  for (final label in labels) {
    if (label.isEmpty || isAsciiHost(label)) {
      out.add(label);
    } else {
      out.add('xn--${_punycodeEncode(label)}');
    }
  }
  return out.join('.');
}

String _punycodeEncode(String input) {
  const int base = 36;
  const int tmin = 1;
  const int tmax = 26;
  const int skew = 38;
  const int damp = 700;
  const int initialBias = 72;
  const int initialN = 128;

  final codePoints = input.runes.toList();
  final out = StringBuffer();

  for (final cp in codePoints) {
    if (cp < 0x80) out.writeCharCode(cp);
  }
  final b = out.length;
  var h = b;
  if (b > 0) out.write('-');

  var n = initialN;
  var delta = 0;
  var bias = initialBias;

  while (h < codePoints.length) {
    var m = 0x7fffffff;
    for (final cp in codePoints) {
      if (cp >= n && cp < m) m = cp;
    }
    delta += (m - n) * (h + 1);
    n = m;

    for (final cp in codePoints) {
      if (cp < n) delta++;
      if (cp == n) {
        var q = delta;
        var k = base;
        while (true) {
          final t = k <= bias ? tmin : (k >= bias + tmax ? tmax : k - bias);
          if (q < t) break;
          out.write(_encodeDigit(t + (q - t) % (base - t)));
          q = (q - t) ~/ (base - t);
          k += base;
        }
        out.write(_encodeDigit(q));
        bias = _adapt(delta, h + 1, h == b);
        delta = 0;
        h++;
      }
    }
    delta++;
    n++;
  }
  return out.toString();
}

String _encodeDigit(int d) =>
    d < 26 ? String.fromCharCode(0x61 + d) : String.fromCharCode(0x30 + d - 26);

int _adapt(int delta, int numPoints, bool firstTime) {
  delta = firstTime ? delta ~/ 700 : delta ~/ 2;
  delta += delta ~/ numPoints;
  var k = 0;
  while (delta > 455) {
    delta = delta ~/ 35;
    k += 36;
  }
  return k + (36 * delta) ~/ (delta + 38);
}
