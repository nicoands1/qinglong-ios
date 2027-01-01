import 'dart:convert';

/// 青龙用文件字节作为游标。多字节文本和 ANSI 转义序列会改变显示长度。
class LogChunk {
  static const size = 64 * 1024;
  final String text;
  final int start, end, total;
  const LogChunk._(this.text, this.start, this.end, this.total);

  factory LogChunk.full(String text) {
    final length = utf8.encode(text).length;
    return LogChunk._(text, 0, length, length);
  }

  factory LogChunk.parse(Map<String, dynamic> data) {
    final text = data['data'];
    if (text is! String) throw const FormatException('日志内容格式异常');
    int? read(String key) => int.tryParse(data[key].toString());
    final start = read('offset'),
        end = read('nextOffset'),
        total = read('total');
    if (start == null && end == null && total == null) {
      return LogChunk.full(text);
    }
    if (start == null ||
        end == null ||
        total == null ||
        start < 0 ||
        end < start ||
        total < end ||
        (end == start && end < total)) {
      throw const FormatException('日志分页信息异常，请刷新');
    }
    return LogChunk._(text, start, end, total);
  }

  bool get hasPrevious => start > 0;
  bool get hasNext => end < total;
  int get previousStart => start > size ? start - size : 0;
}

({String file, String directory}) subscriptionLogFile(
  Map<String, dynamic> row,
  String alias,
) {
  final name =
      row['filename'] ?? row['name'] ?? row['title'] ?? row['file'] ?? '';
  final path = (row['directory'] ?? row['path'] ?? alias).toString();
  return (file: name.toString(), directory: path == '.' ? '' : path);
}
