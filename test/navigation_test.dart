import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pomoflux/main.dart';
import 'package:pomoflux/core.dart';

void main() {
  test('hourly focus excludes pauses and clips dates at midnight', () {
    final start = DateTime(2026, 11, 1, 23, 55).millisecondsSinceEpoch;
    const minute = 60000;
    final rows = <Data>[
      {
        'parts': [
          [start, start + 10 * minute, 10 * minute],
          [start + 64 * minute, start + 68 * minute, 4 * minute],
        ],
      },
    ];
    final hours = focusByHour(rows, {'2026-11-02': 0});
    expect(hours[0], 6 * minute);
    expect(hours[1], 3 * minute);
    expect(hours.reduce((a, b) => a + b), 9 * minute);
  });

  testWidgets('persistent navigation, swipe and scoped project menus', (
    t,
  ) async {
    t.view.physicalSize = const Size(995, 665);
    t.view.devicePixelRatio = 1;
    final sample = {
      'done': false,
      'date': day(DateTime.now()),
      'minutes': 25,
      'title': 'Test',
      'project': 'Shared',
    };
    final records = <Data>[];
    await t.pumpWidget(
      Home({
        'settings': {
          'focus': 25,
          'short': 5,
          'long': 15,
          'theme': 2,
          'effect': 3,
          'sound': true,
          'notify': true,
          'tray': false,
        },
        'projects': [
          {'name': 'Shared', 'id': 'abc'},
          {'name': 'EmptyRemote', 'id': 'empty99'},
        ],
        'tasks': [
          {...sample, 'id': 'local1'},
          {...sample, 'id': 'remote1', 'remote': true, 'projectId': 'abc'},
        ],
        'records': records,
        'round': 0,
        'queue': [],
      }, desktopServices: false),
    );
    Future<void> settle() async {
      await t.pump();
      await t.pump(const Duration(milliseconds: 450));
      await t.pump();
    }

    Future<void> tab(String label) async {
      await t.tap(find.text(label).last);
      await settle();
    }

    expect(find.text('开始专注'), findsOneWidget);
    await t.drag(find.byType(PageView), const Offset(-710, 0));
    await settle();
    expect(find.text('流沙'), findsOneWidget);
    expect(find.text('极光'), findsOneWidget);
    expect(find.text('脉冲'), findsOneWidget);
    expect(find.byType(PopupMenuButton<int>), findsNothing);
    await tab('设置');
    expect(find.text('快捷键'), findsNothing);
    expect(find.text('界面字号'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('桌面通知'), findsOneWidget);
    await tab('统计');
    expect(find.text('时间分布'), findsNothing);
    expect(find.text('导出 CSV'), findsNothing);
    await tab('前往专注');
    expect(find.text('开始专注'), findsOneWidget);
    final start = DateTime.now()
        .subtract(const Duration(minutes: 25))
        .millisecondsSinceEpoch;
    records.add({
      'id': start,
      'task': sample,
      'ms': 1500000,
      'parts': [
        [start, start + 1500000, 1500000],
      ],
    });
    await tab('统计');
    await settle();
    expect(find.text('今日目标'), findsOneWidget);
    expect(find.text('专注足迹'), findsOneWidget);
    await tab('专注次数');
    expect(find.text('每日专注次数'), findsOneWidget);
    await tab('专注时长');
    expect(find.text('最长单次'), findsOneWidget);
    expect(find.text('导出 CSV'), findsOneWidget);
    expect(find.text('前往专注'), findsNothing);
    await t.drag(find.text('每日专注'), const Offset(0, -330));
    await settle();
    expect(find.text('专注时段'), findsOneWidget);
    expect(find.text('星期分布'), findsOneWidget);
    await t.drag(find.text('专注足迹'), const Offset(0, -260));
    await settle();
    expect(find.text('时间分布'), findsOneWidget);
    await tab('任务');
    expect(find.text('EmptyRemote'), findsNothing);
    final labels = [
      find.byKey(const ValueKey('local:Shared')),
      find.byKey(const ValueKey('remote:abc')),
    ];
    for (int i = 0; i < 2; i++) {
      expect(
        find.descendant(of: labels[i], matching: find.byIcon(Icons.more_horiz)),
        findsNothing,
      );
      final g = await t.startGesture(
        t.getCenter(labels[i]),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await g.up();
      await settle();
      expect(find.text('重命名'), findsOneWidget);
      expect(find.text(i == 0 ? '删除本地项目' : '删除 Todoist 项目'), findsOneWidget);
      if (i == 0) {
        await t.tap(find.text('删除本地项目'));
        await settle();
        expect(find.text('删除项目'), findsOneWidget);
        await t.tap(find.text('取消'));
      } else {
        await t.tapAt(const Offset(3, 3));
      }
      await settle();
    }
    await t.longPress(labels.first);
    await settle();
    expect(find.text('重命名'), findsOneWidget);
    await t.tapAt(const Offset(3, 3));
    await settle();
    await tab('专注');
    expect(find.text('开始专注'), findsOneWidget);
    final dynamic home = t.state(find.byType(Home));
    t.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    final lastZero = find.byKey(const ValueKey('4-0'));
    final zeroElement = t.element(lastZero);
    final origin = t.getRect(lastZero);
    home.setState(() {
      home.s['active'] = <String, dynamic>{
        'limit': 1500000,
        'ms': 0,
        'rest': false,
        'paused': false,
      };
    });
    await t.pump();
    for (int frame = 0; frame < 60; frame++) {
      await t.pump(const Duration(milliseconds: 16));
      expect(t.element(lastZero), same(zeroElement));
      expect(t.getRect(lastZero), origin);
    }
    home.setState(() {
      home.s['active']['ms'] = 1000;
    });
    await t.pump();
    await t.pump(const Duration(milliseconds: 120));
    expect(find.byKey(const ValueKey('4-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('4-9')), findsOneWidget);
    expect(t.getCenter(lastZero).dy, lessThan(origin.center.dy));
    expect(
      t.getCenter(find.byKey(const ValueKey('4-9'))).dy,
      greaterThan(origin.center.dy),
    );
    await t.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('4-0')), findsNothing);
    expect(find.byKey(const ValueKey('4-9')), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
