/// 本地定时规则解析、中文解释与未来执行时间计算（纯 Dart，离线可用）。
/// 支持 5 段（分 时 日 月 周）和 6 段（秒 分 时 日 月 周）以及常见 @ 简写。
class CronFieldSet {
  final Set<int> values;
  final bool isAll;
  final String raw;

  const CronFieldSet(this.values, this.isAll, this.raw);
}

class ParsedCron {
  final CronFieldSet sec;
  final CronFieldSet min;
  final CronFieldSet hour;
  final CronFieldSet day;
  final CronFieldSet month;
  final CronFieldSet week;
  final String? specialEvent;

  const ParsedCron({
    required this.sec,
    required this.min,
    required this.hour,
    required this.day,
    required this.month,
    required this.week,
    this.specialEvent,
  });
}

class CronHelper {
  static const List<String> weekNames = ['日', '一', '二', '三', '四', '五', '六'];

  static const Map<String, String> aliases = {
    '@daily': '0 0 * * *',
    '@midnight': '0 0 * * *',
    '@hourly': '0 * * * *',
    '@weekly': '0 0 * * 1',
    '@monthly': '0 0 1 * *',
    '@yearly': '0 0 1 1 *',
    '@annually': '0 0 1 1 *',
  };

  static ParsedCron parse(String input) {
    String spec = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    final lower = spec.toLowerCase();
    if (lower == '@once' || lower == '@boot') {
      return ParsedCron(
        sec: const CronFieldSet({0}, true, '0'),
        min: const CronFieldSet({0}, true, '0'),
        hour: const CronFieldSet({0}, true, '0'),
        day: const CronFieldSet({1}, true, '*'),
        month: const CronFieldSet({1}, true, '*'),
        week: const CronFieldSet({0}, true, '*'),
        specialEvent: lower == '@once' ? '单次任务，手动触发' : '面板启动时执行',
      );
    }
    spec = aliases[lower] ?? spec;
    final parts = spec.toUpperCase().split(' ');
    if (parts.length == 5) parts.insert(0, '0');
    if (parts.length != 6) {
      throw const FormatException('请输入 5 段或 6 段定时规则（分 时 日 月 周）');
    }
    const limits = [
      [0, 59],
      [0, 59],
      [0, 23],
      [1, 31],
      [1, 12],
      [0, 7],
    ];
    const names = {
      4: {
        'JAN': '1', 'FEB': '2', 'MAR': '3', 'APR': '4', 'MAY': '5', 'JUN': '6',
        'JUL': '7', 'AUG': '8', 'SEP': '9', 'OCT': '10', 'NOV': '11', 'DEC': '12',
      },
      5: {'SUN': '0', 'MON': '1', 'TUE': '2', 'WED': '3', 'THU': '4', 'FRI': '5', 'SAT': '6'},
    };

    List<CronFieldSet> fields = [];
    for (int i = 0; i < 6; i++) {
      String raw = parts[i];
      names[i]?.forEach((k, v) {
        raw = raw.replaceAll(k, v);
      });
      if ((i == 3 || i == 5) && raw == '?') raw = '*';
      fields.add(_parseField(raw, limits[i][0], limits[i][1], i, i == 5));
    }
    return ParsedCron(
      sec: fields[0],
      min: fields[1],
      hour: fields[2],
      day: fields[3],
      month: fields[4],
      week: fields[5],
    );
  }

  static CronFieldSet _parseField(
    String raw,
    int lo,
    int hi,
    int index,
    bool isWeek,
  ) {
    final Set<int> out = {};
    for (final token in raw.split(',')) {
      if (token.isEmpty) throw FormatException('第 $index 段规则为空');
      int step = 1;
      String body = token;
      final slash = token.indexOf('/');
      if (slash >= 0) {
        step = int.tryParse(token.substring(slash + 1)) ?? 0;
        if (step <= 0) throw FormatException('步长必须为正整数: $token');
        body = token.substring(0, slash);
      }
      int start, end;
      if (body == '*' || body.isEmpty) {
        start = lo;
        end = hi;
      } else if (body.contains('-')) {
        final seg = body.split('-');
        start = int.tryParse(seg[0]) ?? -999;
        end = int.tryParse(seg[1]) ?? -999;
        if (isWeek) {
          if (start == 7) start = 0;
          if (end == 7) end = 7;
        }
      } else {
        start = int.tryParse(body) ?? -999;
        end = start;
      }
      if (start < lo || end > hi || start > end) {
        throw FormatException('数值超出范围（$lo–$hi）: $token');
      }
      for (int v = start; v <= end; v += step) {
        out.add(v == 7 && isWeek ? 0 : v);
      }
    }
    if (out.isEmpty) throw FormatException('空规则: $raw');
    return CronFieldSet(out, raw == '*', raw);
  }

  static bool _dayMatches(ParsedCron p, DateTime day) {
    final m = day.month;
    final dom = day.day;
    final w = day.weekday % 7;
    if (!p.month.values.contains(m)) return false;
    final dayOk = p.day.values.contains(dom);
    final weekOk = p.week.values.contains(w);
    if (!p.day.isAll && !p.week.isAll) return dayOk || weekOk;
    if (!p.day.isAll) return dayOk;
    if (!p.week.isAll) return weekOk;
    return true;
  }

  /// 计算未来 [count] 次执行时间，按本地时间升序返回。
  static List<DateTime> nextRuns(
    String text, {
    int count = 3,
    DateTime? from,
  }) {
    final p = parse(text);
    if (p.specialEvent != null || count <= 0) return const [];
    final now = from ?? DateTime.now();
    final base = DateTime(now.year, now.month, now.day, now.hour, now.minute, now.second);
    final secs = p.sec.values.toList()..sort();
    final mins = p.min.values.toList()..sort();
    final hours = p.hour.values.toList()..sort();
    final List<DateTime> result = [];
    final startDay = DateTime(base.year, base.month, base.day);

    for (int d = 0; d < 732 && result.length < count; d++) {
      final day = startDay.add(Duration(days: d));
      if (!_dayMatches(p, day)) continue;
      final sameDay = d == 0;
      for (final h in hours) {
        if (sameDay && h < base.hour) continue;
        for (final m in mins) {
          if (sameDay && h == base.hour && m < base.minute) continue;
          for (final s in secs) {
            if (sameDay && h == base.hour && m == base.minute && s <= base.second) continue;
            result.add(DateTime(day.year, day.month, day.day, h, m, s));
            if (result.length >= count) return result;
          }
        }
      }
    }
    return result;
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _fmtDate(DateTime dt, {bool withSecond = false}) {
    final base = '${dt.year}-${_two(dt.month)}-${_two(dt.day)} ${_two(dt.hour)}:${_two(dt.minute)}';
    return withSecond ? '$base:${_two(dt.second)}' : base;
  }

  static String _fieldDesc(CronFieldSet f, int maxVal, String unit, {Map<int, String>? labels}) {
    String label(int v) => labels != null ? (labels[v] ?? '$v') : '$v';
    if (f.raw == '*') return '每$unit';
    if (f.raw.startsWith('*/')) return '每 ${f.raw.substring(2)} $unit';
    if (f.values.length > 8) return '每$unit';
    final list = f.values.toList()..sort();
    return list.map(label).join('、') + unit;
  }

  /// 中文规则说明，例如「每天 02:00 执行」「每 15 分钟执行」。
  static String explain(String text) {
    final p = parse(text);
    if (p.specialEvent != null) return p.specialEvent!;
    final hasWeek = p.week.raw != '*';
    final hasDay = p.day.raw != '*';
    String prefix = '';
    if (hasWeek && hasDay) {
      prefix = '每月指定日期或每周${_weekNames(p.week)}';
    } else if (hasWeek) {
      prefix = '每周${_weekNames(p.week)}';
    } else if (hasDay) {
      prefix = '每月 ${_fieldDesc(p.day, 31, '日')}';
    } else {
      prefix = '每天';
    }

    String timePart;
    final onlyOneMinute = p.min.values.length == 1 && p.hour.values.length <= 12;
    if (onlyOneMinute) {
      final hours = p.hour.values.toList()..sort();
      timePart = hours.map((h) => '${_two(h)}:${_two(p.min.values.first)}').join('、');
      if (p.sec.raw != '0' && p.sec.values.length == 1) {
        timePart = timePart.replaceAll(':${_two(p.min.values.first)}', ':${_two(p.min.values.first)}:${_two(p.sec.values.first)}');
      }
    } else if (p.hour.raw == '*' && (p.min.raw == '*' || p.min.raw.startsWith('*/'))) {
      prefix = hasWeek || hasDay ? prefix : '';
      timePart = p.min.raw == '*' ? '每分钟' : '每 ${_parseStep(p.min.raw)} 分钟';
      return (prefix.isEmpty ? '' : prefix + ' ') + timePart + '执行';
    } else {
      final hoursDesc = p.hour.raw == '*' ? '' : '${_fieldDesc(p.hour, 23, '点')}';
      final minDesc = p.min.raw == '0' ? '' : _fieldDesc(p.min, 59, '分');
      timePart = (hoursDesc + minDesc).trim();
      if (timePart.isEmpty) timePart = '整点';
    }
    return (prefix.isEmpty ? '' : '$prefix ') + timePart + ' 执行';
  }

  static int _parseStep(String raw) => int.tryParse(raw.split('/').last) ?? 1;

  static String _weekNames(CronFieldSet f) {
    if (f.raw.contains('-')) {
      final seg = f.raw.split('-');
      final a = int.tryParse(seg[0]) ?? 0;
      final b = int.tryParse(seg[1]) ?? 0;
      return '${weekNames[a % 7]}至周${weekNames[b % 7]}';
    }
    final list = f.values.toList()..sort();
    return list.map((w) => weekNames[w % 7]).join('、周');
  }

  static DateTime? nextRunOfAny(List<String> schedules, {DateTime? from}) {
    DateTime? best;
    final seen = <String>{};
    for (final s in schedules) {
      final t = s.trim();
      if (t.isEmpty || !seen.add(t)) continue;
      try {
        final runs = nextRuns(t, count: 1, from: from);
        if (runs.isNotEmpty && (best == null || runs.first.isBefore(best))) {
          best = runs.first;
        }
      } catch (_) {}
    }
    return best;
  }

  static String nextTimeLabelOfSchedules(List<String> schedules, {bool disabled = false}) {
    if (disabled) return '暂停调度';
    final n = nextRunOfAny(schedules);
    if (n == null) return '无固定时间';
    return _formatShortNext(n);
  }

  static String nextTimeLabel(String schedule, {bool disabled = false}) {
    if (disabled) return '暂停调度';
    try {
      final runs = nextRuns(schedule, count: 1);
      if (runs.isEmpty) return '无固定时间';
      return _formatShortNext(runs.first);
    } catch (_) {
      return '规则自定义';
    }
  }

  static String _formatShortNext(DateTime n) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final nd = DateTime(n.year, n.month, n.day);
    final diff = nd.difference(today).inDays;
    final hm = '${_two(n.hour)}:${_two(n.minute)}';
    if (diff == 0) return '今天 $hm';
    if (diff == 1) return '明天 $hm';
    return '${_two(n.month)}-${_two(n.day)} $hm';
  }

  static String previewLine(DateTime dt) {
    final w = weekNames[dt.weekday % 7];
    return '${_fmtDate(dt)}  周$w';
  }
}
