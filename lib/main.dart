import 'package:flutter/cupertino.dart'
    show
        CupertinoSwitch,
        CupertinoTextField,
        CupertinoDatePicker,
        CupertinoDatePickerMode,
        CupertinoTheme,
        CupertinoThemeData,
        DatePickerDateOrder;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:window_manager/window_manager.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:file_selector/file_selector.dart';
import 'core.dart';
import 'ambient.dart';
import 'liquid.dart';

const violet = Color(0xff161617),
    brand = Color(0xff4a78e6),
    emerald = Color(0xff3b8cc4),
    white = Colors.white;
const colors = [
  Color(0xff4a78e6),
  Color(0xff64748b),
  Color(0xff3b8cc4),
  Color(0xff78889b),
  Color(0xff52657a),
];
const fontFallbacks = [
  'MiSans',
  'HarmonyOS Sans SC',
  'PingFang SC',
  'Segoe UI Variable Display',
  'Segoe UI',
  'Microsoft YaHei UI',
];
const vault = FlutterSecureStorage(
  mOptions: MacOsOptions(useDataProtectionKeyChain: false),
);
const normal = Size(1200, 760), minimum = Size(995, 665);
final nav = GlobalKey<NavigatorState>();
OverlayEntry? _toastEntry;
Timer? _toastTimer;
void tip(String s) {
  _toastTimer?.cancel();
  _toastEntry?.remove();
  _toastEntry = null;
  final overlay = nav.currentState?.overlay;
  if (overlay == null) return;
  final dark = Theme.of(overlay.context).brightness == Brightness.dark;
  final bg = dark ? const Color(0xee2c2c2e) : const Color(0xf0161617);
  final fg = const Color(0xfffafaf9);
  _toastEntry = OverlayEntry(
    builder: (_) => Positioned(
      top: 72,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            builder: (_, v, child) => Opacity(
              opacity: v,
              child: Transform.translate(
                offset: Offset(0, (1 - v) * -8),
                child: child,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .12),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 18,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: DefaultTextStyle(
                    style: TextStyle(
                      fontFamily: uiFont,
                      fontFamilyFallback: fontFallbacks,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -.05,
                      color: fg,
                    ),
                    child: Text(s, maxLines: 2, overflow: TextOverflow.fade),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(_toastEntry!);
  _toastTimer = Timer(const Duration(milliseconds: 2600), () {
    _toastEntry?.remove();
    _toastEntry = null;
  });
}

Future<Data> fetch(Data request) => Isolate.run(() => callCore(request));
String uiFont = 'MiSans';
Future<void> loadMiSans() async {
  if (!Platform.isWindows) return;
  for (final root in [
    '${Platform.environment["LOCALAPPDATA"]}/Microsoft/Windows/Fonts',
    '${Platform.environment["WINDIR"]}/Fonts',
  ]) {
    try {
      final loader = FontLoader('PomoMiSans');
      final regular = File('$root/MiSans-Regular.ttf');
      if (!await regular.exists()) continue;
      for (final weight in [
        'Light',
        'Regular',
        'Medium',
        'Demibold',
        'Semibold',
        'Bold',
      ]) {
        final file = File('$root/MiSans-$weight.ttf');
        if (await file.exists())
          loader.addFont(
            file.readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
          );
      }
      await loader.load();
      uiFont = 'PomoMiSans';
      return;
    } on FileSystemException {
      continue;
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadMiSans();
  await windowManager.ensureInitialized();
  await windowManager.waitUntilReadyToShow(
    const WindowOptions(
      size: normal,
      minimumSize: minimum,
      center: true,
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
      title: 'PomoFlux',
    ),
    () async {
      await windowManager.show();
      await windowManager.focus();
    },
  );
  final s = callCore({'op': 'load'});
  if (s['error'] != null) {
    runApp(
      MaterialApp(
        home: Scaffold(body: Center(child: Text(s['error']))),
      ),
    );
    return;
  }
  runApp(Home(s));
}

class Home extends StatefulWidget {
  final Data data;
  final bool desktopServices;
  const Home(this.data, {super.key, this.desktopServices = true});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WindowListener, TrayListener {
  late Data s = widget.data;
  Data get cfg => s['settings'];
  Data? get a => s['active'];
  List get tasks => s['tasks'];
  List get records => s['records'];
  bool get rest => a?['rest'] == true;
  bool get paused => a?['paused'] == true;
  bool mini = false,
      busy = false,
      dark = false,
      search = false,
      showDone = false;
  String page = '今日',
      query = '',
      status = '',
      range = '近七天',
      group = '项目',
      project = '全部项目';
  String? selected, token;
  DateTimeRange? custom;
  String get today => day(DateTime.now());
  int mode = 0, failures = 0, burst = 0;
  Timer? timer, retry;
  DateTime? dateFilter;
  Size previous = normal;
  final scrolling = ValueNotifier<bool>(false);
  final clockTick = ValueNotifier<int>(0);
  Data? get chosen => a != null
      ? a!['task']
      : tasks.where((t) => t['id'] == selected).firstOrNull;
  Color get ink => dark ? const Color(0xfff4f5f7) : const Color(0xff141518);
  Color get sub => dark ? const Color(0xff989ca6) : const Color(0xff646872);
  Color get accent => rest ? emerald : brand;
  Color get card => dark ? const Color(0xbc1b1c20) : const Color(0xccffffff);
  Color get tint => dark ? const Color(0xff2a2c32) : const Color(0xffffffff);
  double get fontScale =>
      ((cfg['scale'] ?? 100) as num).toDouble().clamp(85, 125) / 100.0;
  Set<String> get projects => {for (final t in tasks) t['project'] as String};
  Color hue(String p) {
    final name = tasks.where((t) => t['project'] == p).firstOrNull?['color'];
    return {
          'blue': colors[0],
          'red': colors[4],
          'orange': colors[3],
          'green': colors[2],
          'berry_red': colors[4],
          'violet': colors[0],
          'charcoal': colors[1],
          'teal': colors[2],
        }[name] ??
        colors[projects.toList().indexOf(p).abs() % 5];
  }

  String get clock {
    if (a == null) return mode == 1 ? '00:00' : time(cfg['focus'] * 60000);
    int limit = a!['limit'], ms = a!['ms'];
    return time(limit == 0 ? ms : limit - ms + 999);
  }

  @override
  void initState() {
    super.initState();
    if (a != null && !rest && a!['limit'] == 0) mode = 1;
    selected =
        chosen?['id'] ??
        tasks.where((t) => !t['done'] && t['date'] == today).firstOrNull?['id'];
    if (!widget.desktopServices) return;
    windowManager.addListener(this);
    trayManager.addListener(this);
    timer = Timer.periodic(const Duration(milliseconds: 500), (t) {
      if (a != null) {
        act('tick');
        if (t.tick.isEven)
          setTrayTip(
            'PomoFlux · ${paused
                ? "已暂停"
                : rest
                ? "休息"
                : "专注"} $clock',
          );
      } else if (t.tick % 60 == 0)
        setState(() {});
    });
    setup();
  }

  bool closing = false;
  bool trayReady = false;
  Future<void> setup() async {
    await windowManager.setPreventClose(true);
    try {
      await trayManager.setIcon(
        Platform.isWindows ? 'assets/app.ico' : 'assets/tray.png',
      );
      trayReady = true;
      if (closing) {
        await trayManager.destroy();
        return;
      }
      await trayManager.setContextMenu(
        Menu(
          items: [
            MenuItem(key: 'open', label: '打开 PomoFlux'),
            MenuItem(key: 'pause', label: '暂停 / 继续'),
            MenuItem(key: 'exit', label: '退出'),
          ],
        ),
      );
    } on Exception {
      trayReady = false;
      if (!closing) tip('系统托盘不可用，关闭窗口将退出应用');
    }
    if (closing) return;
    try {
      await localNotifier.setup(appName: 'PomoFlux');
    } on Exception {
      if (!closing) tip('系统通知不可用');
    }
    if (closing) return;
    if (a != null) tip('已恢复上次计时，点击继续即可恢复。');
    try {
      token = await vault.read(key: 'todoist');
      if (token != null) sync();
    } catch (e) {
      tip('无法读取系统凭据');
    }
  }

  @override
  void onWindowClose() {
    if (closing) return;
    if (cfg['tray'] && trayReady) {
      windowManager.hide();
    } else {
      quit();
    }
  }

  Future<void> quit() async {
    if (closing) return;
    closing = true;
    // A paused session must stay paused even if a final tick detects sleep.
    final saved = callCore({'op': 'shutdown'});
    if (saved['error'] != null) {
      closing = false;
      tip('保存失败，已取消退出：${saved['error']}');
      return;
    }
    timer?.cancel();
    retry?.cancel();
    _toastTimer?.cancel();
    trayManager.removeListener(this);
    windowManager.removeListener(this);
    if (trayReady) {
      try {
        await trayManager.destroy().timeout(const Duration(milliseconds: 750));
      } on Exception {
        /* Windows also removes the icon on WM_DESTROY. */
      }
    }
    // Let Windows release the HWND and the engine through WM_DESTROY.
    await windowManager.setPreventClose(false);
    await windowManager.close();
  }

  @override
  void onTrayIconMouseDown() {
    windowManager.show();
    windowManager.focus();
  }

  void setTrayTip(String text) {
    if (!trayReady || Platform.isLinux) return;
    unawaited(trayManager.setToolTip(text).catchError((_) {}));
  }

  @override
  void onTrayIconRightMouseDown() {
    if (!trayReady || Platform.isLinux) return;
    unawaited(trayManager.popUpContextMenu().catchError((_) {}));
  }

  @override
  void onTrayMenuItemClick(MenuItem item) {
    if (item.key == 'exit') {
      quit();
    } else if (item.key == 'pause') {
      if (a != null) act('pause');
    } else {
      onTrayIconMouseDown();
    }
  }

  Future<void> compact() async {
    if (!mini) {
      if (await windowManager.isMaximized()) await windowManager.unmaximize();
      previous = await windowManager.getSize();
      setState(() => mini = true);
      await windowManager.setMinimumSize(const Size(360, 138));
      await windowManager.setSize(const Size(412, 162));
      await windowManager.setAlwaysOnTop(true);
    } else {
      await windowManager.setAlwaysOnTop(false);
      await windowManager.setMinimumSize(minimum);
      await windowManager.setSize(previous);
      setState(() => mini = false);
    }
  }

  void act(String op, [Data extra = const {}]) {
    if (closing) return;
    final wasPaused = paused;
    final hadActive = a != null;
    final out = callCore({'op': op, ...extra});
    if (out['error'] != null) {
      tip(out['error']);
      return;
    }
    // Isolate 500ms timer ticks to clock-only listeners instead of rebuilding all pages.
    if (op == 'tick' &&
        out['event'] == null &&
        out['active'] != null &&
        hadActive &&
        (out['active']['paused'] == true) == wasPaused) {
      final before = clock;
      s.addAll(out);
      if (clock != before || !wasPaused) clockTick.value++;
      return;
    }
    setState(() {
      s.addAll(out);
    });
    clockTick.value++;
    if (op != 'tick' && a == null) setTrayTip('PomoFlux');
    if (out['event'] == 'focus' || out['event'] == 'rest') {
      setState(() => burst++);
      setTrayTip('PomoFlux');
      final focus = out['event'] == 'focus';
      if (cfg['sound']) SystemSound.play(SystemSoundType.alert);
      if (cfg['notify'])
        LocalNotification(
          title: 'PomoFlux',
          body: focus ? '专注结束，休息一下吧' : '休息结束',
          silent: true,
        ).show();
      if (focus) offerBreak();
    }
  }

  Future<void> offerBreak() async {
    final n = cfg[s['round'] > 0 && s['round'] % 4 == 0 ? 'long' : 'short'];
    if (await confirm('专注结束', '已保存满 1 秒的有效时长。任务可在列表中手动完成。', '休息 $n 分钟', '跳过') &&
        a == null)
      act('start', {'rest': true, 'limit': n * 60000});
  }

  Future<void> sync() async {
    if (busy || closing) return;
    if (token == null) {
      connect();
      return;
    }
    retry?.cancel();
    setState(() {
      busy = true;
      status = '正在同步';
    });
    try {
      final out = await fetch({
        'op': 'sync',
        'token': token,
        'queue': s['queue'],
      });
      if (closing || !mounted) return;
      act('load');
      if (out['error'] != null) throw out['error'];
      act('merge', out);
      if (filterId != null) {
        final name = catalog[filterId];
        if (name == null) {
          filter('全部任务');
        } else {
          page = name;
        }
      }
      status = '';
      failures = 0;
    } catch (e) {
      if (closing || !mounted) return;
      status = e.toString();
      failures++;
      tip('同步失败 · $status');
    }
    setState(() => busy = false);
    if (!status.contains('401') && !status.contains('403'))
      retry = Timer(
        Duration(
          seconds: failures == 0 ? 300 : 30 * (1 << math.min(5, failures)),
        ),
        sync,
      );
  }

  Future<void> connect() async {
    if (busy) return;
    if (token != null) {
      if (!await confirm(
        '断开 Todoist？',
        '将移除远端任务缓存及 ${s['queue'].length} 个未同步操作，保留专注历史。',
        '断开',
      ))
        return;
      retry?.cancel();
      await vault.delete(key: 'todoist');
      token = null;
      status = '';
      filter('今日');
      act('logout');
      return;
    }
    final key = await input('连接 Todoist', '个人 API Token', '', secret: true);
    if (key == null || key.isEmpty) return;
    try {
      await vault.write(key: 'todoist', value: key);
      token = key;
      sync();
    } catch (_) {
      tip('保存凭据失败');
    }
  }

  void start() {
    if (a != null) {
      act('pause');
      return;
    }
    act('start', {
      'task': chosen,
      'limit': mode == 1 ? 0 : cfg['focus'] * 60000,
      'rest': false,
    });
  }

  Future<void> discard() async {
    final id = a?['id'];
    if (await confirm('放弃本次计时？', '本次时长不会计入统计。', '放弃') && a?['id'] == id)
      act('drop');
  }

  Widget text(
    String value, [
    double size = 16,
    Color? color,
    FontWeight weight = FontWeight.w400,
    TextDecoration? decoration,
    bool scale = true,
  ]) {
    final effectiveSize = scale ? (size * fontScale * 2).round() / 2 : size;
    final safeWeight =
        (effectiveSize < 16 && weight.value > FontWeight.w600.value)
        ? FontWeight.w600
        : weight;
    return Text(
      value,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.fade,
      style: TextStyle(
        fontFamily: uiFont,
        fontFamilyFallback: fontFallbacks,
        fontSize: effectiveSize,
        fontWeight: safeWeight,
        letterSpacing: effectiveSize >= 22 ? -.35 : 0,
        fontFeatures: const [ui.FontFeature.tabularFigures()],
        decoration: decoration,
        decorationColor: color ?? sub,
        color: color ?? ink,
      ),
    );
  }

  Widget gap(double x) => SizedBox(width: x, height: x);
  Widget glass(
    Widget child, {
    Color? color,
    double radius = 22,
    bool liquid = false,
    bool blur = true,
    double padding = 0,
    bool border = false,
    bool elevated = false,
    Color? borderColor,
  }) {
    final surfaceBox = LiquidSurface(
      enabled: liquid,
      dark: dark,
      radius: radius,
      child: Container(
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(
          color: color ?? card,
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              (color ?? card),
              Color.alphaBlend(
                (dark ? white : brand).withValues(alpha: dark ? .018 : .012),
                color ?? card,
              ),
            ],
          ),
          border: border
              ? Border.all(
                  color:
                      borderColor ??
                      (dark
                          ? white.withValues(alpha: .045)
                          : ink.withValues(alpha: .035)),
                )
              : null,
        ),
        child: child,
      ),
    );
    return Container(
      decoration: elevated
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? .12 : .035),
                  blurRadius: 26,
                  offset: const Offset(0, 5),
                ),
              ],
            )
          : null,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: blur
            ? BackdropFilter.grouped(
                filter: ui.ImageFilter.blur(
                  sigmaX: liquid ? 13 : 22,
                  sigmaY: liquid ? 13 : 22,
                ),
                child: surfaceBox,
              )
            : surfaceBox,
      ),
    );
  }

  Widget dot(Color c, [double r = 5]) =>
      CircleAvatar(radius: r, backgroundColor: c);
  Widget draggable(Widget child) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onPanStart: (_) => windowManager.startDragging(),
    onDoubleTap: () async {
      if (mini) return;
      if (await windowManager.isMaximized()) {
        windowManager.unmaximize();
      } else {
        windowManager.maximize();
      }
    },
    child: child,
  );
  @override
  Widget build(BuildContext context) {
    final theme = ThemeMode.values[cfg['theme']];
    dark =
        theme == ThemeMode.dark ||
        theme == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: brand,
      brightness: dark ? Brightness.dark : Brightness.light,
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: nav,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme.copyWith(
          primary: ink,
          onPrimary: surface,
          surface: surface,
          secondaryContainer: tint,
          onSecondaryContainer: ink,
          surfaceTint: Colors.transparent,
        ),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        focusColor: Colors.transparent,
        tooltipTheme: TooltipThemeData(
          waitDuration: const Duration(milliseconds: 420),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          textStyle: TextStyle(
            fontFamily: uiFont,
            fontFamilyFallback: fontFallbacks,
            fontSize: 13 * fontScale,
            fontWeight: FontWeight.w400,
            color: surface,
          ),
          decoration: BoxDecoration(
            color: ink.withValues(alpha: .92),
            borderRadius: BorderRadius.circular(11),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .16),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
        ),
        fontFamily: uiFont,
        fontFamilyFallback: fontFallbacks,
        inputDecorationTheme: const InputDecorationTheme(
          border: InputBorder.none,
        ),
      ),
      home: Scaffold(body: LayoutBuilder(builder: (c, b) => desktop(b))),
    );
  }

  int get effect => ((cfg['effect'] ?? 0) as int).clamp(0, effects.length - 1);
  Color get surface => dark ? const Color(0xff0b0b0e) : const Color(0xfff5f5f8);
  Widget logo() {
    final running = a != null && !paused;
    final ms = (a?['ms'] ?? 0) as int, limit = (a?['limit'] ?? 0) as int;
    final progress = a == null
        ? .79
        : (limit > 0 ? (ms / limit).clamp(.08, 1.0) : .79);
    final angle = running
        ? -math.pi / 2 + (ms % 60000) / 60000 * math.pi * 2
        : -.66;
    return SizedBox(
      width: 26,
      height: 26,
      child: CustomPaint(
        painter: _BrandMarkPainter(
          dark: dark,
          running: running,
          progress: progress,
          handAngle: angle,
          accent: brand,
        ),
      ),
    );
  }

  Widget tap(Widget child, VoidCallback action) =>
      _HoverButton(onTap: action, builder: (_) => child);

  Widget pill(
    String label,
    VoidCallback action, {
    IconData? glyph,
    bool primary = false,
    bool danger = false,
    double height = 40,
    double pad = 16,
  }) => _HoverButton(
    onTap: action,
    builder: (hovered) {
      final baseBg = danger
          ? const Color(0xffe04545)
          : primary
          ? ink
          : card;
      final bg = hovered
          ? Color.alphaBlend(
              (primary || danger ? white : ink).withValues(
                alpha: primary || danger ? .1 : .06,
              ),
              baseBg,
            )
          : baseBg;
      final fg = danger
          ? white
          : primary
          ? surface
          : ink;
      return AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        height: height,
        padding: EdgeInsets.symmetric(horizontal: pad),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(40),
          boxShadow: hovered && !dark
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .06),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (glyph != null) ...[
              Icon(glyph, key: ValueKey(glyph), color: fg, size: height * .44),
              gap(7),
            ],
            text(
              label,
              height >= 46 ? 16.5 : 14.5,
              fg,
              height >= 46 ? FontWeight.w700 : FontWeight.w600,
            ),
          ],
        ),
      );
    },
  );

  Widget icon(IconData i, String hint, VoidCallback f, [Color? color]) =>
      Tooltip(
        message: hint,
        child: _HoverButton(
          onTap: f,
          builder: (hovered) => AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: hovered
                  ? (hint == '关闭'
                        ? const Color(0xffe04545).withValues(alpha: .14)
                        : ink.withValues(alpha: dark ? .1 : .06))
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Icon(
                i,
                key: ValueKey(i),
                size: 20,
                color: hovered && hint == '关闭'
                    ? const Color(0xffe04545)
                    : (color ?? (hovered ? ink : sub)),
              ),
            ),
          ),
        ),
      );

  Widget field(
    TextEditingController ctrl,
    String hint, {
    bool secret = false,
    bool focus = false,
    ValueChanged<String>? submit,
    ValueChanged<String>? change,
  }) => CupertinoTextField(
    controller: ctrl,
    autofocus: focus,
    obscureText: secret,
    placeholder: hint,
    style: TextStyle(
      fontFamily: uiFont,
      fontFamilyFallback: fontFallbacks,
      color: ink,
      fontSize: 16 * fontScale,
    ),
    cursorColor: ink,
    placeholderStyle: TextStyle(
      color: sub,
      fontFamily: uiFont,
      fontFamilyFallback: fontFallbacks,
      fontSize: 16 * fontScale,
    ),
    decoration: BoxDecoration(
      color: tint.withValues(alpha: dark ? .85 : .92),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: ink.withValues(alpha: dark ? .05 : .04)),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
    onSubmitted: submit,
    onChanged: change,
  );
  Widget section(String label, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [text(label, 13.5, sub), gap(9), child, gap(18)],
  );
  Future<T?> sheet<T>(
    String title,
    Widget Function(BuildContext, StateSetter) body,
  ) => showGeneralDialog<T>(
    context: nav.currentContext!,
    barrierDismissible: true,
    barrierLabel: '关闭',
    barrierColor: Colors.black38,
    transitionDuration: const Duration(milliseconds: 180),
    transitionBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: .96, end: 1).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (c, _, __) => BackdropGroup(
      child: Center(
        child: DefaultTextStyle(
          style: TextStyle(fontFamily: uiFont, color: ink, fontSize: 16),
          child: Container(
            width: 430,
            margin: const EdgeInsets.all(12),
            child: glass(
              SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: text(title, 20, ink, FontWeight.w600)),
                        icon(Icons.close_rounded, '关闭', () => Navigator.pop(c)),
                      ],
                    ),
                    gap(18),
                    StatefulBuilder(builder: body),
                  ],
                ),
              ),
              padding: 24,
              radius: 27,
              color: card.withValues(alpha: .96),
            ),
          ),
        ),
      ),
    ),
  );
  Widget actions(
    BuildContext c,
    String label,
    VoidCallback yes, {
    String no = '取消',
    bool danger = false,
  }) => Row(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      pill(no, () => Navigator.pop(c)),
      gap(10),
      pill(label, yes, primary: true, danger: danger),
    ],
  );
  Future<bool> confirm(
    String title,
    String msg,
    String yes, [
    String no = '取消',
  ]) async =>
      await sheet<bool>(
        title,
        (c, u) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(msg, style: TextStyle(color: sub, height: 1.6)),
            gap(24),
            actions(
              c,
              yes,
              () => Navigator.pop(c, true),
              no: no,
              danger: yes.contains('删除') || yes == '放弃',
            ),
          ],
        ),
      ) ??
      false;
  Future<String?> input(
    String title,
    String label,
    String initial, {
    bool secret = false,
  }) async {
    final ctrl = TextEditingController(text: initial);
    return sheet<String>(
      title,
      (c, u) => Column(
        children: [
          section(
            label,
            field(
              ctrl,
              label,
              focus: true,
              secret: secret,
              submit: (v) => Navigator.pop(c, v.trim()),
            ),
          ),
          actions(c, '确定', () => Navigator.pop(c, ctrl.text.trim())),
        ],
      ),
    );
  }

  Future<DateTime?> pick(DateTime d) async {
    var date = d;
    return sheet<DateTime>(
      '选择日期',
      (c, u) => Column(
        children: [
          SizedBox(
            height: 185,
            child: CupertinoTheme(
              data: CupertinoThemeData(
                brightness: dark ? Brightness.dark : Brightness.light,
              ),
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.date,
                dateOrder: DatePickerDateOrder.ymd,
                initialDateTime: d,
                minimumYear: 2000,
                maximumYear: 2100,
                onDateTimeChanged: (v) => date = v,
              ),
            ),
          ),
          gap(15),
          actions(c, '确定', () => Navigator.pop(c, date)),
        ],
      ),
    );
  }

  Future<void> add() async {
    final title = TextEditingController(),
        p = TextEditingController(
          text: filterId?.startsWith('local:') == true ? page : '个人',
        ),
        mins = TextEditingController(text: '25');
    var date = dateFilter ?? DateTime.now();
    await sheet<void>(
      '新建本地任务',
      (c, update) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          section('任务名称', field(title, '要专注做什么？', focus: true)),
          section('本地项目', field(p, '项目名称')),
          Row(
            children: [
              Expanded(child: section('预计分钟', field(mins, '25'))),
              gap(16),
              section(
                '计划日期',
                pill(
                  day(date),
                  () async {
                    final d = await pick(date);
                    if (d != null && c.mounted) update(() => date = d);
                  },
                  glyph: Icons.calendar_today_outlined,
                  primary: true,
                ),
              ),
            ],
          ),
          actions(c, '添加', () {
            if (title.text.trim().isEmpty) return;
            final id = 'local${DateTime.now().microsecondsSinceEpoch}';
            act('add', {
              'task': {
                'id': id,
                'title': title.text.trim(),
                'project': p.text.trim().isEmpty ? '个人' : p.text.trim(),
                'date': day(date),
                'minutes': (int.tryParse(mins.text) ?? 0).clamp(0, 1440),
                'done': false,
              },
            });
            setState(() {
              if (a == null) selected = id;
              query = '';
              search = false;
              if (day(date) != today) {
                page = '全部任务';
                dateFilter = date;
              } else {
                page = '今日';
                dateFilter = null;
              }
            });

            filterId = null;
            Navigator.pop(c);
            go(0);
          }),
        ],
      ),
    );
  }

  final pager = PageController(initialPage: 2);
  int tab = 2;
  String? filterId;
  final searchCtrl = TextEditingController();
  void go(int i) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (pager.hasClients)
      pager.animateToPage(
        i,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
  }

  void filter(String label, [String? id]) => setState(() {
    page = label;
    filterId = id;
    dateFilter = null;
    query = '';
    searchCtrl.clear();
    search = false;
  });
  void browse(String dest) {
    if (dest == '统计') {
      go(1);
    } else {
      filter(dest);
      go(0);
    }
  }

  void settings() => go(4);
  void config(String key, dynamic value) => act('settings', {
    'value': {...cfg, key: value},
  });
  @override
  void dispose() {
    timer?.cancel();
    retry?.cancel();
    pager.dispose();
    searchCtrl.dispose();
    scrolling.dispose();
    clockTick.dispose();
    windowManager.removeListener(this);
    trayManager.removeListener(this);
    super.dispose();
  }

  Widget segments(List<String> items, int index, ValueChanged<int> select) =>
      glass(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < items.length; i++)
              _HoverButton(
                onTap: () => select(i),
                builder: (hovered) => AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    color: i == index
                        ? tint
                        : hovered
                        ? ink.withValues(alpha: dark ? .06 : .035)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9,
                  ),
                  child: text(
                    items[i],
                    14,
                    i == index ? ink : (hovered ? ink : sub),
                    i == index ? FontWeight.w500 : FontWeight.w400,
                  ),
                ),
              ),
          ],
        ),
        radius: 30,
        padding: 4,
      );

  Widget dock() {
    const labels = ['任务', '统计', '专注', '氛围', '设置'];
    const symbols = [
      Icons.checklist_rounded,
      Icons.bar_chart_rounded,
      Icons.timelapse_rounded,
      Icons.auto_awesome_outlined,
      Icons.tune_rounded,
    ];
    const itemW = 98.0;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(42),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .15 : .045),
            blurRadius: 28,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: glass(
        AnimatedBuilder(
          animation: pager,
          builder: (c, _) {
            final current =
                pager.hasClients && pager.position.hasContentDimensions
                ? pager.page ?? tab.toDouble()
                : tab.toDouble();
            return Stack(
              children: [
                Positioned(
                  left: current * itemW,
                  child: Container(
                    width: itemW,
                    height: 46,
                    decoration: BoxDecoration(
                      color: ink,
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (int i = 0; i < 5; i++)
                      _HoverButton(
                        onTap: () => go(i),
                        builder: (hovered) {
                          final weight = (1 - (current - i).abs()).clamp(
                            0.0,
                            1.0,
                          );
                          final fg = Color.lerp(
                            hovered ? ink : sub,
                            surface,
                            weight,
                          );
                          return SizedBox(
                            width: itemW,
                            height: 46,
                            child: AnimatedSlide(
                              duration: const Duration(milliseconds: 160),
                              offset: Offset(
                                0,
                                hovered && weight < .5 ? -.03 : 0,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(symbols[i], size: 19, color: fg),
                                  gap(6),
                                  text(labels[i], 14, fg, FontWeight.w500),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
            );
          },
        ),
        liquid: true,
        radius: 40,
        padding: 6,
        color: dark ? const Color(0xcf202126) : const Color(0xdbf2f3f6),
      ),
    );
  }

  Widget _pageStage(int index, Widget child) => _KeepAlive(
    child: RepaintBoundary(child: BackdropGroup(child: child)),
  );

  double get inset =>
      (MediaQuery.sizeOf(context).width * .048).clamp(40.0, 120.0);
  Widget frame(Widget content) => Padding(
    padding: EdgeInsets.fromLTRB(inset, 24, inset, 112),
    child: content,
  );
  Widget desktop(BoxConstraints b) {
    if (mini || b.maxHeight < 560 || b.maxWidth < 900) return small();
    return ColoredBox(
      color: surface,
      child: Stack(
        children: [
          const SizedBox.expand(),
          Positioned.fill(
            child: AmbientBackdrop(
              dark: dark,
              active: a != null && !paused,
              rest: rest,
            ),
          ),
          Positioned.fill(
            top: 64,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {...ui.PointerDeviceKind.values},
                scrollbars: false,
              ),
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n is ScrollStartNotification) {
                    scrolling.value = true;
                  } else if (n is ScrollEndNotification) {
                    scrolling.value = false;
                  }
                  return false;
                },
                child: PageView(
                  controller: pager,
                  onPageChanged: (i) => setState(() => tab = i),
                  children: [
                    _pageStage(
                      0,
                      TooltipVisibility(
                        visible: false,
                        child: frame(
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width:
                                    (b.maxWidth * .19).clamp(226.0, 248.0) +
                                    128 * math.max(0.0, fontScale - 1),
                                child: side(),
                              ),
                              gap(20),
                              Expanded(child: dashboard()),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _pageStage(1, frame(stats())),
                    _pageStage(
                      2,
                      Stack(
                        fit: StackFit.expand,
                        children: [
                          if (effect != 3)
                            IgnorePointer(
                              child: ValueListenableBuilder<bool>(
                                valueListenable: scrolling,
                                builder: (_, isScrolling, __) =>
                                    ValueListenableBuilder<int>(
                                      valueListenable: clockTick,
                                      builder: (_, __, ___) {
                                        final tMs = (a?['ms'] ?? 0) as int,
                                            tLimit = (a?['limit'] ?? 0) as int;
                                        final p = tLimit > 0
                                            ? tMs / tLimit
                                            : (tMs % 3600000) / 3600000;
                                        return Ambient(
                                          effect,
                                          ink,
                                          animate: tab == 2 && !isScrolling,
                                          active: a != null && !paused,
                                          rest: rest,
                                          progress: p,
                                        );
                                      },
                                    ),
                              ),
                            ),
                          ClimaxBurst(
                            trigger: burst,
                            color: rest ? emerald : brand,
                          ),
                          face(),
                        ],
                      ),
                    ),
                    _pageStage(3, frame(ambience())),
                    _pageStage(4, frame(preferences())),
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 32),
              child: RepaintBoundary(child: BackdropGroup(child: dock())),
            ),
          ),
          draggable(
            SizedBox(
              height: 64,
              child: Row(
                children: [
                  gap(32),
                  ValueListenableBuilder<int>(
                    valueListenable: clockTick,
                    builder: (_, __, ___) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        logo(),
                        gap(10),
                        text(
                          'PomoFlux',
                          18.5,
                          ink,
                          FontWeight.w700,
                          null,
                          false,
                        ),
                        gap(16),
                        if (a != null && tab != 2)
                          BackdropGroup(
                            child: pill(
                              clock,
                              () => go(2),
                              glyph: paused
                                  ? Icons.pause_circle_outline_rounded
                                  : Icons.timelapse_rounded,
                              height: 35,
                              pad: 14,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Tooltip(
                    message: status.isNotEmpty
                        ? status
                        : token == null
                        ? '连接 Todoist'
                        : '上次同步 ${DateTime.fromMillisecondsSinceEpoch(s["last"])}',
                    child: _HoverButton(
                      onTap: sync,
                      builder: (hovered) => AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: hovered
                              ? ink.withValues(alpha: dark ? .09 : .05)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            _SpinIcon(
                              spinning: busy,
                              icon: busy
                                  ? Icons.sync_rounded
                                  : token == null
                                  ? Icons.cloud_outlined
                                  : status.isEmpty
                                  ? Icons.cloud_done_outlined
                                  : Icons.cloud_off_outlined,
                              color: hovered ? ink : sub,
                            ),
                            gap(7),
                            text(
                              token == null
                                  ? '连接 Todoist'
                                  : busy
                                  ? '正在同步'
                                  : status.isEmpty
                                  ? '已同步'
                                  : '重试同步',
                              13,
                              hovered ? ink : sub,
                              FontWeight.w400,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  gap(10),
                  icon(Icons.picture_in_picture_alt_rounded, '置顶小窗', compact),
                  gap(8),
                  icon(Icons.remove, '最小化', windowManager.minimize),
                  icon(Icons.crop_square_rounded, '最大化 / 还原', () async {
                    if (await windowManager.isMaximized()) {
                      windowManager.unmaximize();
                    } else {
                      windowManager.maximize();
                    }
                  }),
                  icon(Icons.close, '关闭', onWindowClose),
                  gap(23),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget face() => LayoutBuilder(
    builder: (c, b) {
      final n = math.min(b.maxHeight / 670, b.maxWidth / 1030).clamp(.68, 1.45);
      final compactFooter = b.maxWidth < 1040 + 300 * (fontScale - 1).abs();
      final busyClock = a != null;
      final running = busyClock && !paused;
      Widget modeButton(int i) => _HoverButton(
        onTap: () {
          if (a != null) {
            tip('请先结束当前计时');
            return;
          }
          setState(() => mode = i);
        },
        builder: (hovered) => AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: mode == i
                ? tint
                : hovered
                ? ink.withValues(alpha: dark ? .06 : .035)
                : Colors.transparent,
          ),
          child: text(
            ['番茄钟', '正计时'][i],
            14,
            mode == i ? ink : (hovered ? ink : sub),
            mode == i ? FontWeight.w500 : FontWeight.w400,
          ),
        ),
      );
      return Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: b.maxHeight * .072,
            child: rest
                ? glass(
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          dot(emerald, 4),
                          gap(8),
                          text('休息时段', 14, ink, FontWeight.w600),
                        ],
                      ),
                    ),
                    blur: true,
                    radius: 26,
                  )
                : glass(
                    Row(children: [modeButton(0), modeButton(1)]),
                    liquid: true,
                    radius: 32,
                    padding: 4,
                  ),
          ),
          Positioned(
            top: b.maxHeight * .178,
            child: Column(
              children: [
                _HoverButton(
                  onTap: () => browse('全部任务'),
                  builder: (hovered) => glass(
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!rest && chosen != null) ...[
                            dot(hue(chosen!['project']), 4.5),
                            gap(9),
                          ] else ...[
                            Icon(
                              rest
                                  ? Icons.coffee_outlined
                                  : Icons.radio_button_unchecked,
                              size: 16,
                              color: rest ? emerald : sub,
                            ),
                            gap(9),
                          ],
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: b.maxWidth * .48,
                            ),
                            child: text(
                              rest ? '休息一下' : chosen?['title'] ?? '选择专注任务',
                              16,
                              ink,
                              FontWeight.w500,
                            ),
                          ),
                          gap(6),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: hovered ? ink : sub,
                          ),
                        ],
                      ),
                    ),
                    blur: true,
                    radius: 24,
                    color: hovered
                        ? tint.withValues(alpha: dark ? .82 : .94)
                        : card.withValues(alpha: dark ? .52 : .68),
                  ),
                ),
                gap(6 * n),
                ValueListenableBuilder<int>(
                  valueListenable: clockTick,
                  builder: (_, __, ___) {
                    final ms = (a?['ms'] ?? 0) as int,
                        limit = (a?['limit'] ?? 0) as int;
                    final chars = clock.split('');
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: busyClock ? null : settings,
                          child: Tooltip(
                            message: busyClock ? '当前计时' : '调整时长',
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (int idx = 0; idx < chars.length; idx++)
                                  SizedBox(
                                    width: (chars[idx] == ':' ? 35 : 110) * n,
                                    height: 197 * n,
                                    child: Center(
                                      child: chars[idx] == ':'
                                          ? Center(
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  dot(ink, 7 * n),
                                                  gap(42 * n),
                                                  dot(ink, 7 * n),
                                                ],
                                              ),
                                            )
                                          : _TimerDigit(
                                              key: ValueKey('face-digit-$idx'),
                                              char: chars[idx],
                                              slot: idx,
                                              size: 172 * n,
                                              color: ink,
                                            ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        gap(12 * n),
                        CustomPaint(
                          size: Size(420 * n, 24 * n),
                          painter: ScaleMarks(
                            ink,
                            limit > 0 ? ms / limit : (ms % 3600000) / 3600000,
                            active: running,
                            rest: rest,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                gap(40 * n),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (busyClock) ...[
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: rest
                            ? null
                            : glass(
                                Center(
                                  child: icon(
                                    Icons.delete_outline_rounded,
                                    '放弃',
                                    discard,
                                  ),
                                ),
                                blur: true,
                                radius: 24,
                              ),
                      ),
                      gap(16),
                    ],
                    pill(
                      !busyClock
                          ? '开始专注'
                          : paused
                          ? '继续'
                          : '暂停',
                      start,
                      glyph: !busyClock || paused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      primary: true,
                      height: 50,
                      pad: 38,
                    ),
                    if (busyClock) ...[
                      gap(16),
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: glass(
                          Center(
                            child: icon(
                              Icons.stop_rounded,
                              rest ? '跳过休息' : '结束并保存',
                              () {
                                setState(() => burst++);
                                act('end');
                              },
                            ),
                          ),
                          blur: true,
                          radius: 24,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            left: inset,
            bottom: 43,
            child: _HoverButton(
              onTap: () => browse('统计'),
              builder: (hovered) => glass(
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timelapse_rounded,
                        size: 15,
                        color: hovered ? ink : sub,
                      ),
                      gap(7),
                      Builder(
                        builder: (_) {
                          final todayMs = records.fold<int>(
                            0,
                            (sum, r) => sum + (splitDays(r)[today] ?? 0),
                          );
                          return text(
                            compactFooter
                                ? time(todayMs)
                                : '今日专注   ${time(todayMs)}',
                            13.5,
                            hovered ? ink : sub,
                            FontWeight.w400,
                          );
                        },
                      ),
                    ],
                  ),
                ),
                blur: true,
                radius: 20,
              ),
            ),
          ),
          Positioned(
            right: inset,
            bottom: 43,
            child: glass(
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!compactFooter)
                      for (int r = 0; r < 4; r++) ...[
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(right: 5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: r < (s['round'] % 4 + 1)
                                ? ink
                                : sub.withValues(alpha: .26),
                          ),
                        ),
                      ],
                    gap(3),
                    text(
                      '第 ${s['round'] % 4 + 1} / 4 轮',
                      13.5,
                      sub,
                      FontWeight.w400,
                    ),
                  ],
                ),
              ),
              blur: true,
              radius: 20,
            ),
          ),
        ],
      );
    },
  );

  Widget small() {
    final running = a != null && !paused;
    return draggable(
      BackdropGroup(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: ColoredBox(
            color: surface,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AmbientBackdrop(dark: dark, active: running, rest: rest),
                if (effect != 3)
                  IgnorePointer(
                    child: ValueListenableBuilder<int>(
                      valueListenable: clockTick,
                      builder: (_, __, ___) {
                        final ms = (a?['ms'] ?? 0) as int,
                            limit = (a?['limit'] ?? 0) as int;
                        final progress = limit > 0
                            ? ms / limit
                            : (ms % 3600000) / 3600000;
                        return Ambient(
                          effect,
                          ink,
                          active: running,
                          rest: rest,
                          progress: progress,
                        );
                      },
                    ),
                  ),
                ClimaxBurst(trigger: burst, color: brand),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: glass(
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 12, 11),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: running
                                      ? brand
                                      : (a != null
                                            ? sub
                                            : sub.withValues(alpha: .45)),
                                  boxShadow: running
                                      ? [
                                          BoxShadow(
                                            color: brand.withValues(alpha: .45),
                                            blurRadius: 8,
                                          ),
                                        ]
                                      : null,
                                ),
                              ),
                              gap(8),
                              Expanded(
                                child: text(
                                  rest ? '休息时段' : (chosen?['title'] ?? '自由专注'),
                                  13.5,
                                  running ? ink : sub,
                                  FontWeight.w500,
                                  null,
                                  false,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: ink.withValues(
                                    alpha: dark ? .08 : .05,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: text(
                                  '${s['round'] % 4 + 1}/4 轮',
                                  11,
                                  sub,
                                  FontWeight.w500,
                                  null,
                                  false,
                                ),
                              ),
                              gap(4),
                              Tooltip(
                                message: '还原主窗口',
                                child: _HoverButton(
                                  onTap: compact,
                                  builder: (hovered) => AnimatedContainer(
                                    duration: const Duration(milliseconds: 140),
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: hovered
                                          ? ink.withValues(
                                              alpha: dark ? .12 : .07,
                                            )
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Icon(
                                      Icons.open_in_full_rounded,
                                      size: 15,
                                      color: hovered ? ink : sub,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: ValueListenableBuilder<int>(
                                  valueListenable: clockTick,
                                  builder: (_, __, ___) {
                                    final chars = clock.split('');
                                    return Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (
                                          int idx = 0;
                                          idx < chars.length;
                                          idx++
                                        )
                                          SizedBox(
                                            width: chars[idx] == ':' ? 9 : 25,
                                            height: 48,
                                            child: Center(
                                              child: chars[idx] == ':'
                                                  ? Center(
                                                      child: Column(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          dot(ink, 2),
                                                          gap(9),
                                                          dot(ink, 2),
                                                        ],
                                                      ),
                                                    )
                                                  : _TimerDigit(
                                                      key: ValueKey(
                                                        'small-digit-$idx',
                                                      ),
                                                      char: chars[idx],
                                                      slot: idx,
                                                      size: 40,
                                                      color: ink,
                                                    ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (a != null) ...[
                                    Tooltip(
                                      message: rest ? '跳过休息' : '结束并保存',
                                      child: _HoverButton(
                                        onTap: () {
                                          setState(() => burst++);
                                          act('end');
                                        },
                                        builder: (hovered) => AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 150,
                                          ),
                                          width: 38,
                                          height: 38,
                                          decoration: BoxDecoration(
                                            color: hovered
                                                ? ink.withValues(
                                                    alpha: dark ? .14 : .08,
                                                  )
                                                : ink.withValues(
                                                    alpha: dark ? .08 : .045,
                                                  ),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.stop_rounded,
                                            size: 19,
                                            color: hovered ? ink : sub,
                                          ),
                                        ),
                                      ),
                                    ),
                                    gap(8),
                                  ],
                                  Tooltip(
                                    message: !running ? '开始 / 继续' : '暂停',
                                    child: _HoverButton(
                                      onTap: start,
                                      builder: (hovered) => AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 160,
                                        ),
                                        height: 40,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        decoration: BoxDecoration(
                                          color: ink,
                                          borderRadius: BorderRadius.circular(
                                            22,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              paused || a == null
                                                  ? Icons.play_arrow_rounded
                                                  : Icons.pause_rounded,
                                              key: ValueKey(
                                                paused || a == null,
                                              ),
                                              size: 20,
                                              color: surface,
                                            ),
                                            gap(4),
                                            text(
                                              a == null
                                                  ? '开始'
                                                  : (paused ? '继续' : '暂停'),
                                              13.5,
                                              surface,
                                              FontWeight.w600,
                                              null,
                                              false,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          SizedBox(
                            width: double.infinity,
                            height: 11,
                            child: ValueListenableBuilder<int>(
                              valueListenable: clockTick,
                              builder: (_, __, ___) {
                                final ms = (a?['ms'] ?? 0) as int,
                                    limit = (a?['limit'] ?? 0) as int;
                                final progress = limit > 0
                                    ? ms / limit
                                    : (ms % 3600000) / 3600000;
                                return CustomPaint(
                                  painter: ScaleMarks(
                                    ink,
                                    progress,
                                    active: running,
                                    rest: rest,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    blur: true,
                    radius: 20,
                    color: card.withValues(alpha: dark ? .68 : .76),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String keyOf(dynamic t) => t['remote'] == true
      ? 'remote:${t['projectId'] ?? t['project']}'
      : 'local:${t['project']}';
  Map<String, String> get catalog => {
    for (final p in s['projects'] ?? [])
      if (tasks.any((t) => keyOf(t) == 'remote:${p['id']}'))
        'remote:${p['id']}': p['name'],
    for (final t in tasks) keyOf(t): t['project'],
  };
  Future<void> projectAction(String id, String label, String action) async {
    final remote = id.startsWith('remote:'),
        rid = id.substring(id.indexOf(':') + 1);
    if (remote && (busy || token == null || s['queue'].isNotEmpty)) {
      tip('请先完成 Todoist 同步');
      return;
    }
    final count = tasks.where((t) => keyOf(t) == id).length;
    String? name;
    if (action == 'rename') {
      name = await input('重命名项目', remote ? 'Todoist 项目名称' : '本地项目名称', label);
      if (name == null || name.isEmpty || name == label) return;
      if (!remote && catalog.containsKey('local:$name')) {
        tip('已有同名本地项目');
        return;
      }
    } else {
      if (!await confirm(
        remote ? '从 Todoist 删除项目？' : '删除本地项目？',
        remote
            ? '将从 Todoist 和本机删除「$label」及其任务，可能影响子项目与其他协作者。专注历史保留。'
            : '将删除「$label」和其中 $count 条本地任务，专注历史保留。',
        remote ? '从 Todoist 删除' : '删除项目',
      ))
        return;
    }
    if (!catalog.containsKey(id)) return;
    if (remote) {
      if (busy || token == null || s['queue'].isNotEmpty) {
        tip('请等待同步完成后再试');
        return;
      }
      setState(() => busy = true);
      retry?.cancel();
      try {
        final result = await fetch({
          'op': 'remote_project',
          'action': action,
          'old': label,
          'name': name,
          'id': rid,
          'token': token,
        });
        if (result['error'] != null) throw result['error'];
        act('project_applied', {'id': rid, 'name': name});
      } catch (e) {
        tip('Todoist 操作失败 · $e');
        retry = Timer(const Duration(minutes: 5), sync);
        return;
      } finally {
        setState(() => busy = false);
      }
    } else {
      act('local_project', {'old': label, 'name': name});
    }
    if (filterId == id) {
      if (name == null) {
        filter('全部任务');
      } else {
        filter(name, remote ? id : 'local:$name');
      }
    }
    if (remote) sync();
  }

  Future<String?> menu(
    Offset at,
    List<(IconData, String, String)> options, {
    Rect? anchor,
  }) async {
    final size = MediaQuery.sizeOf(nav.currentContext!);
    const width = 228.0;
    final height = options.length * 42.0 + 16;
    late final double left, top;
    if (anchor != null) {
      final fitsBelow = anchor.bottom + 6 + height <= size.height - 8;
      top = (fitsBelow ? anchor.bottom + 6 : anchor.top - height - 6).clamp(
        8.0,
        size.height - height - 8,
      );
      final fitsRight = anchor.left + width <= size.width - 8;
      left = (fitsRight ? anchor.left : anchor.right - width).clamp(
        8.0,
        size.width - width - 8,
      );
    } else {
      left = (at.dx + width + 15 < size.width ? at.dx + 8 : at.dx - width - 8)
          .clamp(8.0, size.width - width - 8);
      top = (at.dy + 4).clamp(8.0, size.height - height - 8);
    }
    int hovered = -1;
    return showGeneralDialog<String>(
      context: nav.currentContext!,
      barrierDismissible: true,
      barrierLabel: '关闭菜单',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 140),
      transitionBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: .95, end: 1).animate(curved),
            child: child,
          ),
        );
      },
      pageBuilder: (c, _, __) => BackdropGroup(
        child: Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: width,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? .22 : .09),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: DefaultTextStyle(
                  style: TextStyle(fontFamily: uiFont),
                  child: glass(
                    StatefulBuilder(
                      builder: (c, setLocal) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (int i = 0; i < options.length; i++)
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              onEnter: (_) => setLocal(() => hovered = i),
                              onExit: (_) => setLocal(() {
                                if (hovered == i) hovered = -1;
                              }),
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => Navigator.pop(c, options[i].$3),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 110),
                                  height: 42,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: hovered == i
                                        ? (options[i].$3 == 'delete'
                                              ? Colors.redAccent.withValues(
                                                  alpha: .12,
                                                )
                                              : ink.withValues(
                                                  alpha: dark ? .10 : .06,
                                                ))
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        options[i].$1,
                                        color: options[i].$3 == 'delete'
                                            ? Colors.redAccent
                                            : ink,
                                        size: 17,
                                      ),
                                      gap(10),
                                      Expanded(
                                        child: text(
                                          options[i].$2,
                                          14.5,
                                          options[i].$3 == 'delete'
                                              ? Colors.redAccent
                                              : ink,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    blur: true,
                    padding: 8,
                    radius: 18,
                    color: dark
                        ? const Color(0xf02b2b2e)
                        : const Color(0xf7ffffff),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> manage(
    String id,
    String label,
    Offset at, {
    Rect? anchor,
  }) async {
    final remote = id.startsWith('remote:');
    final p = (s['projects'] as List?)
        ?.where((p) => 'remote:${p["id"]}' == id)
        .firstOrNull;
    final editable = !remote || p != null && p['inbox'] != true;
    final result = await menu(at, [
      (Icons.folder_open_rounded, '查看任务', 'open'),
      if (editable) ...[
        (Icons.edit_outlined, '重命名', 'rename'),
        (
          Icons.delete_outline_rounded,
          remote ? '删除 Todoist 项目' : '删除本地项目',
          'delete',
        ),
      ],
    ], anchor: anchor);
    if (result == null) return;
    if (result == 'open') {
      filter(label, id);
    } else {
      await projectAction(id, label, result);
    }
  }

  Widget side() {
    Widget row(String label, IconData glyph, int count, [String? id]) {
      final on = id == null
          ? filterId == null && page == label
          : filterId == id;
      return Builder(
        builder: (rowContext) {
          void openMenu() {
            if (id == null) return;
            final box = rowContext.findRenderObject() as RenderBox;
            manage(id, label, box.localToGlobal(Offset(box.size.width + 8, 0)));
          }

          return GestureDetector(
            key: ValueKey(id ?? label),
            behavior: HitTestBehavior.opaque,
            onSecondaryTapUp: id == null ? null : (_) => openMenu(),
            onLongPress: id == null ? null : openMenu,
            child: _HoverButton(
              onTap: () => filter(label, id),
              builder: (hovered) => AnimatedContainer(
                duration: const Duration(milliseconds: 170),
                curve: Curves.easeOutCubic,
                constraints: const BoxConstraints(minHeight: 46),
                margin: const EdgeInsets.only(bottom: 3),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: on
                      ? tint
                      : hovered
                      ? ink.withValues(alpha: dark ? .065 : .038)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    if (id != null) ...[
                      dot(hue(label), 4),
                      gap(10),
                    ] else ...[
                      Icon(glyph, size: 18, color: on ? ink : sub),
                      gap(9),
                    ],
                    Expanded(
                      child: Text(
                        label,
                        softWrap: false,
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        style: TextStyle(
                          fontFamily: uiFont,
                          fontFamilyFallback: fontFallbacks,
                          fontSize: (16 * fontScale * 2).round() / 2,
                          height: 1.28,
                          color: ink,
                          fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                    gap(6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: on
                            ? ink.withValues(alpha: dark ? .14 : .08)
                            : ink.withValues(alpha: dark ? .06 : .04),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: text(
                        '$count',
                        12,
                        on ? ink : sub,
                        FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    final open = tasks.where((t) => !t['done']);
    final all = catalog;
    return glass(
      ListView(
        children: [
          row(
            '今日',
            Icons.wb_sunny_outlined,
            open.where((t) => t['date'] == today).length,
          ),
          row('全部任务', Icons.checklist_rounded, open.length),
          for (final remote in [false, true])
            if (all.keys.any(
              (id) => id.startsWith(remote ? 'remote:' : 'local:'),
            )) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 18, 0, 7),
                child: text(
                  remote ? 'Todoist' : '本地项目',
                  12.5,
                  sub,
                  FontWeight.w500,
                ),
              ),
              for (final e in all.entries)
                if (e.key.startsWith(remote ? 'remote:' : 'local:'))
                  row(
                    e.value,
                    remote ? Icons.tag : Icons.folder_outlined,
                    open.where((t) => keyOf(t) == e.key).length,
                    e.key,
                  ),
            ],
        ],
      ),
      padding: 9,
      elevated: true,
    );
  }

  Widget dashboard() {
    final list = tasks
        .where(
          (t) =>
              (filterId != null
                  ? keyOf(t) == filterId
                  : page == '今日'
                  ? t['date'] == today
                  : true) &&
              (dateFilter == null || t['date'] == day(dateFilter!)) &&
              ('${t['title']} ${t['project']} ${t['labels'] ?? ''}')
                  .toLowerCase()
                  .contains(query.toLowerCase()),
        )
        .toList();
    final done = list.where((t) => t['done']).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: text(
                filterId == null && page == '今日' ? '今日任务' : page,
                28,
                ink,
                FontWeight.w700,
              ),
            ),
            gap(12),
            if (filterId != null || page != '今日')
              icon(Icons.calendar_today_outlined, '筛选日期', () async {
                final v = await pick(dateFilter ?? DateTime.now());
                if (v != null) setState(() => dateFilter = v);
              }),
            icon(
              search ? Icons.close : Icons.search_rounded,
              '搜索',
              () => setState(() {
                search = !search;
                query = '';
                searchCtrl.clear();
              }),
            ),
            gap(9),
            pill('添加任务', add, glyph: Icons.add_rounded, primary: true),
          ],
        ),
        gap(8),
        Row(
          children: [
            text('${list.length - done} 项待办   ·   $done 项已完成', 14, sub),
            if (dateFilter != null) ...[
              gap(12),
              pill(
                day(dateFilter!),
                () => setState(() => dateFilter = null),
                glyph: Icons.close,
                height: 32,
              ),
            ],
          ],
        ),
        gap(14),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: search
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: field(
                    searchCtrl,
                    '搜索任务、项目或标签',
                    focus: true,
                    change: (v) => setState(() => query = v),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final t in list)
                if (!t['done']) task(t),
              if (done == list.length)
                Padding(
                  padding: const EdgeInsets.all(36),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.auto_awesome_outlined,
                          size: 28,
                          color: sub.withValues(alpha: .5),
                        ),
                        gap(10),
                        text(
                          query.isEmpty ? '暂无待办任务，享受专注时光' : '没有匹配的任务',
                          15,
                          sub,
                        ),
                      ],
                    ),
                  ),
                ),
              if (done > 0)
                tap(
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      children: [
                        AnimatedRotation(
                          turns: showDone ? .25 : 0,
                          duration: const Duration(milliseconds: 180),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 19,
                            color: sub,
                          ),
                        ),
                        gap(6),
                        text('已完成  $done', 14, sub, FontWeight.w500),
                      ],
                    ),
                  ),
                  () => setState(() => showDone = !showDone),
                ),
              if (showDone)
                for (final t in list)
                  if (t['done']) task(t),
            ],
          ),
        ),
      ],
    );
  }

  Widget task(Data t) {
    final on = chosen?['id'] == t['id'], p = t['project'], done = t['done'];
    final pColor = hue(p);
    void choose() {
      if (a != null) {
        tip('请先结束当前计时');
        return;
      }
      setState(() {
        selected = on ? null : t['id'];
        go(2);
      });
    }

    Future<void> options(Offset at, {Rect? anchor}) async {
      final result = await menu(at, [
        (Icons.timelapse_rounded, on ? '取消关联' : '关联专注', 'select'),
        if (t['remote'] != true) (Icons.delete_outline, '删除任务', 'delete'),
      ], anchor: anchor);
      if (result == 'select') choose();
      if (result == 'delete' && await confirm('删除本地任务？', t['title'], '删除'))
        act('delete', {'id': t['id']});
    }

    return GestureDetector(
      onSecondaryTapUp: (e) => options(e.globalPosition),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _HoverButton(
          onTap: choose,
          builder: (hovered) => AnimatedContainer(
            duration: const Duration(milliseconds: 170),
            curve: Curves.easeOutCubic,
            height: 76,
            padding: const EdgeInsets.only(left: 10, right: 12),
            decoration: BoxDecoration(
              color: on
                  ? (dark
                        ? white.withValues(alpha: .075)
                        : white.withValues(alpha: .92))
                  : hovered
                  ? card.withValues(alpha: dark ? .82 : .92)
                  : card.withValues(alpha: dark ? .46 : .62),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: on
                    ? brand.withValues(alpha: dark ? .20 : .14)
                    : ink.withValues(
                        alpha: hovered ? (dark ? .06 : .045) : 0.0,
                      ),
              ),
            ),
            child: Row(
              children: [
                icon(
                  done
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  done ? '重新打开' : '完成任务',
                  () {
                    if (t['remote'] == true && busy) {
                      tip('正在同步，请稍后再试');
                      return;
                    }
                    act('toggle', {'id': t['id']});
                    if (t['remote'] == true) sync();
                  },
                  done
                      ? brand
                      : t['priority'] == 4
                      ? const Color(0xffd05a5a)
                      : sub.withValues(alpha: .72),
                ),
                gap(6),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      text(
                        t['title'],
                        16,
                        done ? sub : ink,
                        FontWeight.w500,
                        done ? TextDecoration.lineThrough : null,
                      ),
                      gap(6),
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: ink.withValues(alpha: dark ? .07 : .045),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  dot(pColor, 3.5),
                                  gap(6),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 220,
                                    ),
                                    child: text(
                                      '$p${t['section'] == null ? '' : ' · ${t['section']}'}',
                                      12.5,
                                      sub,
                                      FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (t['minutes'] > 0) ...[
                            gap(12),
                            Icon(Icons.schedule_rounded, size: 14, color: sub),
                            gap(4),
                            text('${t['minutes']} 分钟', 13, sub),
                          ],
                          if (page != '今日' && t['date'] != null) ...[
                            gap(12),
                            text(
                              t['date'].toString().substring(5, 10),
                              13,
                              sub,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (on) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: brand.withValues(alpha: dark ? .18 : .1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.graphic_eq_rounded,
                          color: dark ? const Color(0xff8cb0f8) : brand,
                          size: 16,
                        ),
                        gap(4),
                        text(
                          a == null
                              ? '已选择'
                              : paused
                              ? '已暂停'
                              : '专注中',
                          12.5,
                          dark ? const Color(0xff8cb0f8) : brand,
                          FontWeight.w500,
                        ),
                      ],
                    ),
                  ),
                  gap(6),
                ],
                Builder(
                  builder: (c) => icon(Icons.more_horiz, '任务操作', () {
                    final box = c.findRenderObject() as RenderBox;
                    final origin = box.localToGlobal(Offset.zero);
                    options(origin, anchor: origin & box.size);
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget heading(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: text(title, 28, ink, FontWeight.w700),
  );

  Widget ambience() => ListView(
    children: [
      Row(
        children: [
          Expanded(child: text('氛围与视觉', 28, ink, FontWeight.w700)),
          segments(
            ['跟随系统', '浅色', '深色'],
            cfg['theme'],
            (v) => config('theme', v),
          ),
        ],
      ),
      gap(8),
      text('选择专注计时背景动效，画面随计时状态与进度实时共鸣', 14, sub),
      gap(22),
      LayoutBuilder(
        builder: (c, b) {
          final cols = b.maxWidth >= 760 ? 3 : 2;
          final w = (b.maxWidth - (cols - 1) * 16 - 1) / cols;
          return Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final idx in effectOrder)
                _HoverButton(
                  onTap: () => config('effect', idx),
                  builder: (hovered) {
                    final selectedEffect = idx == effect;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      width: w,
                      height: 156,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(23),
                        border: Border.all(
                          width: selectedEffect ? 1 : .75,
                          color: selectedEffect
                              ? ink.withValues(alpha: .35)
                              : ink.withValues(
                                  alpha: hovered
                                      ? (dark ? .1 : .08)
                                      : (dark ? .035 : .03),
                                ),
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(21.5),
                        child: BackdropFilter.grouped(
                          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                          child: ColoredBox(
                            color: card,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (idx != 3)
                                  ValueListenableBuilder<bool>(
                                    valueListenable: scrolling,
                                    builder: (_, isScrolling, __) => Ambient(
                                      idx,
                                      ink,
                                      animate: tab == 3 && !isScrolling,
                                      active: hovered || selectedEffect,
                                      progress: .62,
                                    ),
                                  ),
                                Center(
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: text(
                                      '25:00',
                                      33,
                                      ink,
                                      FontWeight.w600,
                                      null,
                                      false,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: 16,
                                  top: 11,
                                  child: text(
                                    effects[idx],
                                    16.5,
                                    ink,
                                    FontWeight.w700,
                                  ),
                                ),
                                Positioned(
                                  left: 16,
                                  right: 16,
                                  bottom: 16,
                                  child: text(
                                    effectSubtitles[idx],
                                    12.5,
                                    sub,
                                    FontWeight.w500,
                                  ),
                                ),
                                if (selectedEffect)
                                  Positioned(
                                    top: 11,
                                    right: 14,
                                    child: Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        color: ink,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        Icons.check_rounded,
                                        color: surface,
                                        size: 14,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          );
        },
      ),
    ],
  );

  Widget preferences() {
    final int scalePct = ((cfg['scale'] ?? 100) as num).round().clamp(85, 125);
    Widget line(String label, Widget control, [IconData? lead]) => SizedBox(
      height: 58,
      child: Row(
        children: [
          if (lead != null) ...[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: ink.withValues(alpha: dark ? .08 : .045),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(lead, size: 17, color: ink.withValues(alpha: .82)),
            ),
            gap(12),
          ],
          Expanded(child: text(label, 16, ink, FontWeight.w400)),
          control,
        ],
      ),
    );
    Widget duration(String key, String label, IconData lead) {
      final int n = cfg[key];
      return line(
        label,
        Row(
          children: [
            icon(Icons.remove_circle_outline_rounded, '减少一分钟', () {
              if (n > 1) config(key, n - 1);
            }),
            _HoverButton(
              onTap: () async {
                final raw = await input(label, '分钟 · 1 至 720', '$n');
                if (raw == null) return;
                final v = int.tryParse(raw);
                if (v != null && v >= 1 && v <= 720) {
                  config(key, v);
                } else {
                  tip('请填写 1 至 720 的整数');
                }
              },
              builder: (hovered) => AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 92,
                padding: const EdgeInsets.symmetric(vertical: 5),
                decoration: BoxDecoration(
                  color: hovered
                      ? ink.withValues(alpha: dark ? .08 : .045)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(child: text('$n 分钟', 16, ink, FontWeight.w500)),
              ),
            ),
            icon(Icons.add_circle_outline_rounded, '增加一分钟', () {
              if (n < 720) config(key, n + 1);
            }),
          ],
        ),
        lead,
      );
    }

    Widget fontControl() => line(
      '界面字号',
      Row(
        children: [
          icon(Icons.remove_circle_outline_rounded, '缩小字号', () {
            if (scalePct > 85) config('scale', scalePct - 5);
          }),
          Tooltip(
            message: '点击重置为 100%',
            child: _HoverButton(
              onTap: () => config('scale', 100),
              builder: (hovered) => AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 92,
                padding: const EdgeInsets.symmetric(vertical: 5),
                decoration: BoxDecoration(
                  color: hovered
                      ? ink.withValues(alpha: dark ? .08 : .045)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: text('$scalePct%', 16, ink, FontWeight.w500),
                ),
              ),
            ),
          ),
          icon(Icons.add_circle_outline_rounded, '放大字号', () {
            if (scalePct < 125) config('scale', scalePct + 5);
          }),
        ],
      ),
      Icons.format_size_rounded,
    );

    Widget panel(String title, List<Widget> children) => section(
      title,
      glass(Column(children: children), padding: 18, elevated: true),
    );
    return ListView(
      children: [
        heading('设置'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [
                  panel('计时', [
                    duration('focus', '专注', Icons.timelapse_rounded),
                    duration('short', '短休息', Icons.coffee_outlined),
                    duration('long', '长休息', Icons.self_improvement_rounded),
                  ]),
                  panel('任务与同步', [
                    line(
                      'Todoist',
                      pill(
                        token == null ? '连接' : '断开连接',
                        connect,
                        primary: true,
                        height: 35,
                      ),
                      Icons.cloud_sync_outlined,
                    ),
                    if (token != null)
                      line(
                        busy
                            ? '正在同步'
                            : status.isEmpty
                            ? '已同步'
                            : '同步失败',
                        icon(Icons.refresh_rounded, '刷新', sync),
                        Icons.sync_rounded,
                      ),
                    if (tasks.any((t) => t['id'].startsWith('sample')))
                      line(
                        '本地示例',
                        pill(
                          '移除示例',
                          () async {
                            if (await confirm('移除示例任务？', '只移除预置的本地任务。', '移除')) {
                              act('clear');
                              filter('今日');
                            }
                          },
                          primary: true,
                          height: 35,
                        ),
                        Icons.auto_fix_high_rounded,
                      ),
                  ]),
                ],
              ),
            ),
            gap(20),
            Expanded(
              child: Column(
                children: [
                  panel('显示与桌面', [
                    fontControl(),
                    for (final e in [
                      ('sound', '提示音', Icons.volume_up_outlined),
                      ('notify', '桌面通知', Icons.notifications_none_rounded),
                      ('tray', '关闭时最小化到托盘', Icons.dock_rounded),
                    ])
                      line(
                        e.$2,
                        CupertinoSwitch(
                          value: cfg[e.$1],
                          activeTrackColor: ink,
                          inactiveTrackColor: sub.withValues(alpha: .28),
                          thumbColor: cfg[e.$1] ? surface : white,
                          onChanged: (v) => config(e.$1, v),
                        ),
                        e.$3,
                      ),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> chooseProject() async {
    final all = {
      '全部项目',
      for (final r in records) r['task']?['project'] ?? '自由专注',
    };
    final result = await sheet<String>(
      '筛选项目',
      (c, u) => Column(
        children: [
          for (final label in all)
            tap(
              Container(
                height: 45,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: project == label ? tint : Colors.transparent,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Row(
                  children: [
                    Expanded(child: text(label)),
                    if (project == label)
                      Icon(Icons.check_rounded, color: ink, size: 18),
                  ],
                ),
              ),
              () => Navigator.pop(c, label),
            ),
        ],
      ),
    );
    if (result != null) setState(() => project = result);
  }

  int statsMetric = 0;
  Widget stats() {
    final now = DateTime.now();
    final startDate = range == '今日'
        ? now
        : range == '本月'
        ? DateTime(now.year, now.month)
        : range == '自定义'
        ? custom!.start
        : DateTime(now.year, now.month, now.day - 6);
    final end = range == '自定义' ? custom!.end : now;
    final days = <String, int>{
      for (
        var d = DateTime(startDate.year, startDate.month, startDate.day);
        !d.isAfter(end);
        d = DateTime(d.year, d.month, d.day + 1)
      )
        day(d): 0,
    };
    final groups = <String, int>{}, rows = <Data>[];
    final counts = <String, int>{},
        longestByDay = <String, int>{},
        history = <String, int>{};
    final goalMinutes = (cfg['dailyGoal'] as int?) ?? 100;
    final goal = goalMinutes * 60000;
    final highlight = dark ? const Color(0xffaac9ff) : brand;

    int total = 0;
    for (final r in records) {
      final t = r['task'], p = t?['project'] ?? '自由专注';
      if (project != '全部项目' && p != project) continue;
      int ms = 0;
      splitDays(r).forEach((k, v) {
        history[k] = (history[k] ?? 0) + v;
        if (days.containsKey(k)) {
          counts[k] = (counts[k] ?? 0) + 1;
          longestByDay[k] = math.max(longestByDay[k] ?? 0, v);
          days[k] = days[k]! + v;
          ms += v;
        }
      });
      if (ms == 0) continue;
      total += ms;
      rows.add({...r, 'inRange': ms});
      final labels = t?['labels'] ?? [];
      for (String key
          in group == '标签'
              ? (labels.isEmpty ? ['无标签'] : labels)
              : [group == '项目' ? p : t?['title'] ?? '自由专注']) {
        groups.update(key, (v) => v + ms, ifAbsent: () => ms);
      }
    }

    final hours = focusByHour(rows, days);
    final weekdayMs = List.filled(7, 0);
    final weekdayCount = List.filled(7, 0);
    for (final e in days.entries) {
      final w = DateTime.parse(e.key).weekday - 1;
      weekdayMs[w] += e.value;
      weekdayCount[w]++;
    }
    final averages = List.generate(
      7,
      (i) => weekdayMs[i] ~/ math.max(1, weekdayCount[i]),
    );
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final ranked = groups.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final activeDays = days.values.where((v) => v > 0).length;
    final longest = rows.fold<int>(
      0,
      (v, r) => math.max(v, r['inRange'] as int),
    );
    int streak = 0, bestStreak = 0;
    for (final value in days.values) {
      streak = value == 0 ? 0 : streak + 1;
      bestStreak = math.max(streak, bestStreak);
    }
    String hourLabel(int h) => '${pad(h)}:00';

    Widget rhythm(bool weekly) {
      final values = weekly ? averages : hours;
      final high = values.reduce(math.max);
      final best = values.indexOf(high);
      String name(int i) =>
          weekly ? weekdays[i] : '${hourLabel(i)} – ${hourLabel(i + 1)}';
      final highlight = dark ? const Color(0xffa7c6ff) : brand;
      return glass(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  weekly
                      ? Icons.calendar_view_week_rounded
                      : Icons.schedule_rounded,
                  size: 17,
                  color: sub,
                ),
                gap(8),
                text(weekly ? '星期分布' : '专注时段', 16, ink, FontWeight.w600),
                const Spacer(),
                text(weekly ? '按日均值' : '按累计时长', 12, sub),
              ],
            ),
            gap(12),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  text(name(best), 21, ink, FontWeight.w600),
                  gap(12),
                  text(span(high), 14, highlight, FontWeight.w600),
                ],
              ),
            ),
            gap(14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (int i = 0; i < values.length; i++)
                  Expanded(
                    child: Tooltip(
                      message: weekly && weekdayCount[i] == 0
                          ? '${name(i)} · 不在所选日期内'
                          : '${name(i)}   ${span(values[i])}',
                      child: Column(
                        children: [
                          SizedBox(
                            height: 62,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                widthFactor: weekly ? .46 : .62,
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(
                                    begin: 0,
                                    end: values[i] / math.max(1, high),
                                  ),
                                  duration: const Duration(milliseconds: 450),
                                  curve: Curves.easeOutCubic,
                                  builder: (_, v, child) => Container(
                                    height: 4 + 58 * v,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(9),
                                      color: values[i] == 0
                                          ? sub.withValues(alpha: .17)
                                          : values[i] == high
                                          ? highlight
                                          : ink.withValues(alpha: .62),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          gap(7),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: text(
                              weekly
                                  ? weekdays[i]
                                  : i % 4 == 0
                                  ? pad(i)
                                  : ' ',
                              12,
                              sub,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        padding: 20,
      );
    }

    final metrics = [
      ('专注时长', span(total), Icons.timer_outlined),
      ('专注次数', '${rows.length} 次', Icons.layers_outlined),
      (
        '平均时长',
        span(total ~/ math.max(1, rows.length)),
        Icons.timelapse_rounded,
      ),
      ('最长单次', span(longest), Icons.bolt_rounded),
    ];
    final series = days.map(
      (k, v) => MapEntry(k, switch (statsMetric) {
        1 => counts[k] ?? 0,
        2 => v ~/ math.max(1, counts[k] ?? 0),
        3 => longestByDay[k] ?? 0,
        _ => v,
      }),
    );
    final peak = series.values.fold(0, math.max);
    String formatValue(int v) => statsMetric == 1 ? '$v 次' : span(v);
    final achieved = days.values.where((v) => v >= goal).length;
    final todayMs = history[day(now)] ?? 0;
    final ratio = (todayMs / goal).clamp(0.0, 1.0);
    final weeklyStart = DateTime(
      now.year,
      now.month,
      now.day - now.weekday + 1 - 15 * 7,
    );
    Widget calendarCell(int week, int weekday) {
      final d = DateTime(
        weeklyStart.year,
        weeklyStart.month,
        weeklyStart.day + week * 7 + weekday,
      );
      final date = day(d);
      final ms = history[date] ?? 0;
      if (d.isAfter(now)) return const SizedBox.square(dimension: 13);
      return Tooltip(
        message: '$date   ${span(ms)}',
        child: tap(
          Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3.5),
              color: ms == 0
                  ? sub.withValues(alpha: .14)
                  : highlight.withValues(
                      alpha: .28 + .72 * (ms / goal).clamp(0.0, 1.0),
                    ),
              border: date == day(now)
                  ? Border.all(color: ink, width: 1)
                  : null,
            ),
          ),
          () => setState(() {
            custom = DateTimeRange(start: d, end: d);
            range = '自定义';
          }),
        ),
      );
    }

    Widget habits() => glass(
      SizedBox(
        height: 158,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      text('专注足迹', 16, ink, FontWeight.w600),
                      gap(10),
                      text('近 16 周', 12, sub),
                    ],
                  ),
                  gap(12),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        for (int w = 0; w < 16; w++)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Column(
                              children: [
                                for (int d = 0; d < 7; d++)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: calendarCell(w, d),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            gap(16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  text('所选日期', 13, sub),
                  gap(8),
                  text('活跃 $activeDays 天', 19, ink, FontWeight.w600),
                  gap(6),
                  text('最长连续 $bestStreak 天', 14, sub),
                  gap(6),
                  text('达标 $achieved 天', 14, sub),
                ],
              ),
            ),
          ],
        ),
      ),
      padding: 20,
    );
    Widget goalPanel() => glass(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: text('今日目标', 16, ink, FontWeight.w600)),
              icon(Icons.tune_rounded, '调整每日目标', () async {
                final raw = await input(
                  '每日专注目标',
                  '分钟 · 1 至 1440',
                  '$goalMinutes',
                );
                if (raw == null) return;
                final n = int.tryParse(raw.trim());
                if (n == null || n < 1 || n > 1440) {
                  tip('请输入 1 至 1440 分钟');
                  return;
                }
                config('dailyGoal', n);
              }),
            ],
          ),
          gap(6),
          Row(
            children: [
              SizedBox.square(
                dimension: 88,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: ratio),
                        duration: const Duration(milliseconds: 520),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, child) => CircularProgressIndicator(
                          value: v,
                          color: highlight,
                          backgroundColor: sub.withValues(alpha: .15),
                          strokeWidth: 7,
                          strokeCap: StrokeCap.round,
                        ),
                      ),
                    ),
                    text('${(ratio * 100).floor()}%', 19, ink, FontWeight.w600),
                  ],
                ),
              ),
              gap(18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: text(span(todayMs), 19, ink, FontWeight.w600),
                    ),
                    gap(5),
                    text('目标 ${span(goal)}', 13, sub),
                    gap(5),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: text(
                        todayMs >= goal
                            ? '今日已达标'
                            : '还差 ${span(goal - todayMs)}',
                        13,
                        highlight,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          gap(8),
          text(project == '全部项目' ? '全部项目 · 已保存记录' : '当前项目 · $project', 12, sub),
        ],
      ),
      padding: 20,
    );
    const ranges = ['今日', '近七天', '本月', '自定义'];
    const groupsBy = ['项目', '任务', '标签'];
    return ListView(
      children: [
        Row(
          children: [
            Expanded(child: text('专注统计', 28, ink, FontWeight.w700)),
            segments(ranges, ranges.indexOf(range), (i) async {
              if (i == 3) {
                final first = await pick(custom?.start ?? now);
                if (first == null) return;
                final last = await pick(custom?.end ?? first);
                if (last == null) return;
                custom = DateTimeRange(
                  start: first.isBefore(last) ? first : last,
                  end: first.isBefore(last) ? last : first,
                );
              }
              setState(() => range = ranges[i]);
            }),
            if (rows.isNotEmpty) ...[
              gap(12),
              pill(
                '导出 CSV',
                () => export(rows),
                glyph: Icons.file_download_outlined,
                primary: true,
              ),
            ],
          ],
        ),
        gap(16),
        glass(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: text(
                      '${days.keys.first}    —    ${days.keys.last}',
                      13,
                      sub,
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 235),
                    child: tap(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.filter_list_rounded, color: sub, size: 17),
                          gap(8),
                          Flexible(child: text(project)),
                        ],
                      ),
                      chooseProject,
                    ),
                  ),
                ],
              ),
              gap(16),
              Row(
                children: [
                  for (int i = 0; i < metrics.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: _HoverButton(
                          onTap: () => setState(() => statsMetric = i),
                          builder: (hovered) => AnimatedContainer(
                            duration: const Duration(milliseconds: 190),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              color: i == statsMetric
                                  ? highlight.withValues(alpha: .13)
                                  : hovered
                                  ? sub.withValues(alpha: .08)
                                  : Colors.transparent,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      metrics[i].$3,
                                      size: 16,
                                      color: i == statsMetric ? highlight : sub,
                                    ),
                                    gap(6),
                                    text(
                                      metrics[i].$1,
                                      13,
                                      i == statsMetric ? highlight : sub,
                                    ),
                                  ],
                                ),
                                gap(4),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: text(
                                    metrics[i].$2,
                                    24,
                                    ink,
                                    FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              gap(14),
              Row(
                children: [
                  text(
                    statsMetric == 0 ? '每日专注' : '每日${metrics[statsMetric].$1}',
                    16,
                    ink,
                    FontWeight.w600,
                  ),
                  const Spacer(),
                  text('单日最高  ${formatValue(peak)}', 13, sub),
                ],
              ),
              gap(10),
              SizedBox(
                height: 108,
                child: LayoutBuilder(
                  builder: (c, b) => ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final e in series.entries)
                        Tooltip(
                          message: '${e.key}   ${formatValue(e.value)}',
                          child: SizedBox(
                            width: math.max(30.0, b.maxWidth / series.length),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TweenAnimationBuilder<double>(
                                  key: ValueKey(e.key),
                                  tween: Tween(
                                    begin: 0,
                                    end: 4 + 73 * e.value / math.max(1, peak),
                                  ),
                                  duration: const Duration(milliseconds: 370),
                                  curve: Curves.easeOutCubic,
                                  builder: (_, h, child) => Container(
                                    width: series.length > 10 ? 12 : 25,
                                    height: h,
                                    decoration: BoxDecoration(
                                      color: e.value == 0
                                          ? sub.withValues(alpha: .2)
                                          : e.value == peak
                                          ? highlight
                                          : ink.withValues(alpha: .74),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                                gap(7),
                                text(
                                  series.length <= 7
                                      ? e.key.substring(5)
                                      : e.key.substring(8),
                                  11,
                                  sub,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (rows.isEmpty)
                Row(
                  children: [
                    Expanded(
                      child: text(
                        records.isEmpty ? '完成一次专注后，这里会显示趋势。' : '所选范围内没有专注记录',
                        14,
                        sub,
                      ),
                    ),
                    if (project != '全部项目')
                      pill('清除项目筛选', () => setState(() => project = '全部项目'))
                    else if (history.isNotEmpty)
                      pill('查看最近记录', () {
                        final latest = DateTime.parse(
                          history.keys.reduce(
                            (a, b) => a.compareTo(b) > 0 ? a : b,
                          ),
                        );
                        setState(() {
                          range = '自定义';
                          custom = DateTimeRange(start: latest, end: latest);
                        });
                      }, primary: true)
                    else
                      pill('前往专注', () => go(2), primary: true),
                  ],
                ),
            ],
          ),
          padding: 18,
        ),
        gap(16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 6, child: habits()),
            gap(16),
            Expanded(flex: 4, child: goalPanel()),
          ],
        ),
        if (rows.isNotEmpty) ...[
          gap(16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 6, child: rhythm(false)),
              if (days.length > 1) ...[
                gap(16),
                Expanded(flex: 5, child: rhythm(true)),
              ],
            ],
          ),
          gap(16),
          glass(
            Column(
              children: [
                Row(
                  children: [
                    text('时间分布', 17, ink, FontWeight.w600),
                    const Spacer(),
                    segments(
                      groupsBy,
                      groupsBy.indexOf(group),
                      (i) => setState(() => group = groupsBy[i]),
                    ),
                  ],
                ),
                for (final e in ranked)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        dot(hue(e.key)),
                        gap(10),
                        Expanded(child: text(e.key)),
                        Expanded(
                          child: Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: sub.withValues(alpha: .13),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            alignment: Alignment.centerLeft,
                            child: TweenAnimationBuilder<double>(
                              key: ValueKey('${e.key}-$group-$range'),
                              tween: Tween(
                                begin: 0,
                                end: (e.value / total).clamp(0.0, 1.0),
                              ),
                              duration: const Duration(milliseconds: 420),
                              curve: Curves.easeOutCubic,
                              builder: (_, factor, __) => FractionallySizedBox(
                                widthFactor: factor,
                                child: Container(
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: hue(e.key),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        gap(18),
                        text(
                          '${span(e.value)}   ${(100 * e.value / total).round()}%',
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            padding: 20,
          ),
          gap(22),
        ],
        if (rows.isNotEmpty) text('专注明细', 18, ink, FontWeight.w600),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      text(r['task']?['title'] ?? '自由专注', 16),
                      text(
                        '${DateTime.fromMillisecondsSinceEpoch(r['id']).toString().substring(0, 16)}   ·   任务计划 ${r['task']?['minutes'] ?? 0} 分钟',
                        13,
                        sub,
                      ),
                    ],
                  ),
                ),
                text(time(r['inRange'])),
                icon(Icons.edit_outlined, '修正整次时长', () async {
                  final n = int.tryParse(
                    await input('从开始时间连续计算', '总秒数', '${r['ms'] ~/ 1000}') ?? '',
                  );
                  if (n != null && n > 0 && n <= 86400)
                    act('edit', {'id': r['id'], 'ms': n * 1000});
                }),
                icon(Icons.delete_outline, '删除', () async {
                  if (await confirm('删除记录？', '此操作无法撤销。', '删除'))
                    act('remove', {'id': r['id']});
                }),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> export(List<Data> rows) async {
    final where = await getSaveLocation(suggestedName: 'PomoFlux-$today.csv');
    if (where == null) return;
    String escape(String x) =>
        '"${RegExp(r"^[=+@\-\s]").hasMatch(x) ? "'" : ""}${x.replaceAll('"', '""')}"';
    final lines = [
      '开始时间,任务,项目,范围内秒数',
      for (final r in rows)
        '${DateTime.fromMillisecondsSinceEpoch(r['id'])},${escape(r['task']?['title'] ?? '自由专注')},${escape(r['task']?['project'] ?? '')},${r['inRange'] ~/ 1000}',
    ];
    try {
      await File(
        where.path,
      ).writeAsBytes([239, 187, 191, ...utf8.encode(lines.join('\r\n'))]);
      tip('导出成功');
    } catch (e) {
      tip('写入失败 · $e');
    }
  }
}

class _HoverButton extends StatefulWidget {
  final VoidCallback onTap;
  final Widget Function(bool hovered) builder;
  const _HoverButton({required this.onTap, required this.builder});

  @override
  State<_HoverButton> createState() => _HoverButtonState();
}

class _HoverButtonState extends State<_HoverButton> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: widget.builder(hovered),
      ),
    ),
  );
}

class _SpinIcon extends StatefulWidget {
  final bool spinning;
  final IconData icon;
  final Color color;
  const _SpinIcon({
    required this.spinning,
    required this.icon,
    required this.color,
  });

  @override
  State<_SpinIcon> createState() => _SpinIconState();
}

class _SpinIconState extends State<_SpinIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    if (widget.spinning) ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant _SpinIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spinning && !ctrl.isAnimating) {
      ctrl.repeat();
    } else if (!widget.spinning && ctrl.isAnimating) {
      ctrl.stop();
      ctrl.value = 0;
    }
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: ctrl,
    child: Icon(widget.icon, color: widget.color, size: 17),
  );
}

class _KeepAlive extends StatefulWidget {
  final Widget child;
  const _KeepAlive({required this.child});
  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _TimerDigit extends StatefulWidget {
  final String char;
  final int slot;
  final double size;
  final Color color;
  const _TimerDigit({
    super.key,
    required this.char,
    required this.slot,
    required this.size,
    required this.color,
  });

  @override
  State<_TimerDigit> createState() => _TimerDigitState();
}

class _TimerDigitState extends State<_TimerDigit>
    with SingleTickerProviderStateMixin {
  late final AnimationController roll = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
    animationBehavior: AnimationBehavior.preserve,
    value: 1,
  );
  String? previous;

  @override
  void initState() {
    super.initState();
    roll.addStatusListener((status) {
      if (status == AnimationStatus.completed && previous != null) {
        previous = null;
      }
    });
  }

  @override
  void didUpdateWidget(_TimerDigit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.char == widget.char) return;
    previous = oldWidget.char;
    roll.forward(from: 0);
  }

  @override
  void dispose() {
    roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = TextStyle(
      fontFamily: uiFont,
      fontFamilyFallback: fontFallbacks,
      fontSize: widget.size,
      height: 1.04,
      fontWeight: FontWeight.w700,
      fontFeatures: const [ui.FontFeature.tabularFigures()],
      color: widget.color,
    );

    Widget glyph(String value, double alpha) => OverflowBox(
      key: ValueKey('${widget.slot}-$value'),
      minWidth: 0,
      minHeight: 0,
      maxWidth: double.infinity,
      maxHeight: double.infinity,
      child: Text(
        value,
        softWrap: false,
        maxLines: 1,
        style: alpha >= .999
            ? baseStyle
            : baseStyle.copyWith(
                color: widget.color.withValues(alpha: alpha.clamp(0.0, 1.0)),
              ),
      ),
    );

    final travelIn = widget.size * .42, travelOut = widget.size * .36;
    return RepaintBoundary(
      child: ClipRect(
        child: AnimatedBuilder(
          animation: roll,
          builder: (_, __) {
            if (roll.isCompleted || previous == null) {
              return Center(child: glyph(widget.char, 1.0));
            }
            final t = const Cubic(.16, 1.0, .3, 1.0).transform(roll.value);
            final outAlpha = math.pow(1.0 - t, 1.8).toDouble();
            final outScale = 1.0 - .14 * t;
            final inAlpha = math.pow(t, .72).toDouble();
            final inScale = .84 + .16 * t;
            return Stack(
              fit: StackFit.expand,
              children: [
                if (outAlpha > .01)
                  Transform.translate(
                    offset: Offset(0, -travelOut * t),
                    child: Transform.scale(
                      scale: outScale,
                      child: Center(child: glyph(previous!, outAlpha)),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(0, travelIn * (1.0 - t)),
                  child: Transform.scale(
                    scale: inScale,
                    child: Center(child: glyph(widget.char, inAlpha)),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  final bool dark;
  final bool running;
  final double progress;
  final double handAngle;
  final Color accent;
  _BrandMarkPainter({
    required this.dark,
    required this.running,
    required this.progress,
    required this.handAngle,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(7.2));
    final c = rect.center;

    // Frosted obsidian squircle badge
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [
          const Color(0xff262932),
          const Color(0xff111318),
        ]),
    );
    canvas.drawRRect(
      rrect.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: dark ? .16 : .22),
    );

    final arcR = size.width * .315;
    final arcRect = Rect.fromCircle(center: c, radius: arcR);
    // Track ring
    canvas.drawArc(
      arcRect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.1
        ..color = Colors.white.withValues(alpha: .14),
    );

    // Sweep chronograph arc (white -> cool steel blue)
    final sweep = math.pi * 2 * progress;
    canvas.drawArc(
      arcRect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.sweep(
          c,
          [
            const Color(0xfff4f6fa),
            const Color(0xfff4f6fa),
            running ? const Color(0xff7aa6f9) : accent,
          ],
          const [0.0, 0.58, 1.0],
          TileMode.clamp,
          -math.pi / 2,
          -math.pi / 2 + math.pi * 2,
        ),
    );

    // Center chronograph hand & machined pivot
    final handEnd = Offset(
      c.dx + math.cos(handAngle) * (arcR * .64),
      c.dy + math.sin(handAngle) * (arcR * .64),
    );
    canvas.drawLine(
      c,
      handEnd,
      Paint()
        ..strokeWidth = 1.65
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xfff6f8fc),
    );
    canvas.drawCircle(c, 2.2, Paint()..color = const Color(0xfff6f8fc));
    canvas.drawCircle(c, 1.15, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_BrandMarkPainter old) =>
      old.dark != dark ||
      old.running != running ||
      (old.progress - progress).abs() > .005 ||
      (old.handAngle - handAngle).abs() > .01;
}
