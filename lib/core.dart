import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';

typedef Data = Map<String, dynamic>;
DynamicLibrary _openCore() {
  final directory = File(Platform.resolvedExecutable).parent.path;
  if (Platform.isWindows)
    return DynamicLibrary.open('$directory/pomoflux_core.dll');
  if (Platform.isMacOS)
    return DynamicLibrary.open(
      '$directory/../Frameworks/libpomoflux_core.dylib',
    );
  if (Platform.isLinux)
    return DynamicLibrary.open('$directory/lib/libpomoflux_core.so');
  throw UnsupportedError(Platform.operatingSystem);
}

final _dll = _openCore();
final _invoke = _dll
    .lookupFunction<
      Pointer<Utf8> Function(Pointer<Utf8>),
      Pointer<Utf8> Function(Pointer<Utf8>)
    >('invoke');
final _free = _dll
    .lookupFunction<Void Function(Pointer<Utf8>), void Function(Pointer<Utf8>)>(
      'release',
    );
Data callCore(Data data) {
  final input = jsonEncode(data).toNativeUtf8();
  try {
    final output = _invoke(input);
    try {
      return jsonDecode(output.toDartString());
    } finally {
      _free(output);
    }
  } finally {
    malloc.free(input);
  }
}

String pad(int n) => n.toString().padLeft(2, '0');
String day(DateTime d) => d.toIso8601String().substring(0, 10);
String time(int ms) {
  final s = ms ~/ 1000;
  return '${s >= 3600 ? '${pad(s ~/ 3600)}:' : ''}${pad(s ~/ 60 % 60)}:${pad(s % 60)}';
}

String span(int ms) => ms < 60000
    ? '${ms ~/ 1000} 秒'
    : '${ms >= 3600000 ? '${ms ~/ 3600000} 小时 ' : ''}${ms ~/ 60000 % 60} 分钟';
Map<String, int> splitDays(Map record) {
  final result = <String, int>{};
  for (final p in record['parts']) {
    int at = p[0], left = p[2];
    while (left > 0) {
      final d = DateTime.fromMillisecondsSinceEpoch(at);
      final next = DateTime(d.year, d.month, d.day + 1).millisecondsSinceEpoch;
      final n = left.clamp(0, next - at);
      result.update(day(d), (v) => v + n, ifAbsent: () => n);
      left -= n;
      at += n;
    }
  }
  return result;
}

// Bucket actual working intervals, excluding pauses and dates outside the filter.
List<int> focusByHour(Iterable<Data> records, Map<String, int> days) {
  final hours = List.filled(24, 0);
  for (final r in records) {
    for (final part in r['parts']) {
      int at = part[0], left = part[2];
      while (left > 0) {
        final d = DateTime.fromMillisecondsSinceEpoch(at);
        final offset = ((d.minute * 60 + d.second) * 1000 + d.millisecond);
        final n = left.clamp(0, 3600000 - offset);
        if (days.containsKey(day(d))) hours[d.hour] += n;
        at += n;
        left -= n;
      }
    }
  }
  return hours;
}
