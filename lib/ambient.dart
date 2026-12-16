import 'dart:math' as m;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

const effects = ['流沙', '月晕', '星尘', '极简', '极光', '脉冲', '萤火', '潮汐', '星轨'];

const effectSubtitles = [
  '丝绸谐波 · 层叠流体沙丘',
  '呼吸光冕 · 柔焦月相光环',
  '深空微粒 · 视差闪烁星野',
  '纯粹留白 · 零干扰通透界面',
  '北境光幕 · 渐变流光帷幔',
  '精密星盘 · 计时共振波纹',
  '微光浮游 · 柔焦流光粒子',
  '液态干涉 · 涟漪焦散水纹',
  '天体轨道 · 倾角行星环带',
];

const effectOrder = [0, 4, 1, 5, 2, 6, 7, 8, 3];

const _auroraPalette = [
  Color(0xff4a78e6),
  Color(0xff64748b),
  Color(0xff3b8cc4),
  Color(0xff7a8fa8),
  Color(0xff526882),
];

class Ambient extends StatefulWidget {
  final int kind;
  final Color ink;
  final bool active;
  final bool rest;
  final double progress;
  final bool animate;
  const Ambient(
    this.kind,
    this.ink, {
    super.key,
    this.active = false,
    this.rest = false,
    this.progress = 0,
    this.animate = true,
  });
  @override
  State<Ambient> createState() => _AmbientState();
}

class _AmbientState extends State<Ambient> with SingleTickerProviderStateMixin {
  late final AnimationController phase = AnimationController(
    vsync: this,
    duration: Duration(seconds: widget.active ? 28 : 44),
    value: .25,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) phase.repeat();
  }

  @override
  void didUpdateWidget(covariant Ambient oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      final target = Duration(seconds: widget.active ? 28 : 44);
      final current = phase.value;
      phase.duration = target;
      if (widget.animate) {
        phase.forward(from: current);
        phase.repeat();
      }
    } else if (oldWidget.animate != widget.animate) {
      if (widget.animate) {
        final current = phase.value;
        phase.forward(from: current);
        phase.repeat();
      } else {
        phase.stop();
      }
    }
  }

  @override
  void dispose() {
    phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: Field(
        widget.kind,
        widget.ink,
        phase,
        active: widget.active,
        rest: widget.rest,
        progress: widget.progress,
      ),
    ),
  );
}

class Field extends CustomPainter {
  final int kind;
  final Color ink;
  final Animation<double> phase;
  final bool active;
  final bool rest;
  final double progress;
  Field(
    this.kind,
    this.ink,
    this.phase, {
    this.active = false,
    this.rest = false,
    this.progress = 0,
  }) : super(repaint: phase);

  static final stars = List.generate(260, (i) {
    final r = m.Random(i * 31);
    return [r.nextDouble(), r.nextDouble(), r.nextDouble(), r.nextDouble()];
  });

  static final fireflies = List.generate(42, (i) {
    final r = m.Random(i * 97 + 13);
    return [
      r.nextDouble(),
      r.nextDouble(),
      .35 + r.nextDouble() * .65,
      r.nextDouble() * m.pi * 2,
      (i % 5).toDouble(),
    ];
  });

  static final Float32List _duneBuf = Float32List(221 * 2);
  static final Path _auroraPath = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, t = phase.value * m.pi * 2;
    final boost = active ? 1.28 : 1.0;
    final accent = rest ? const Color(0xff3b8cc4) : const Color(0xff4a78e6);
    final p = Paint()..isAntiAlias = true;

    if (kind == 0) {
      // 流沙: Layered silk harmonic dunes with subtle iridescent tint (zero-alloc Float32List).
      for (int j = 0; j < 36; j++) {
        final v = j / 35;
        final amp = .068 + .05 * v;
        final base = .815 + .128 * v;
        final phase1 = t + v * 2.6;
        final phase2 = -t * 2 + v * 3;
        final phase3 = t - v * 4;
        for (int i = 0; i <= 220; i++) {
          final u = i / 220;
          final y =
              base +
              amp * m.sin(6.4 * u + phase1) +
              .046 * m.cos(10 * u + phase2) +
              .022 * m.cos(17 * u + phase3);
          final k = i * 2;
          _duneBuf[k] = u * w;
          _duneBuf[k + 1] = y * h;
        }
        final tone = Color.lerp(ink, accent, .28 * v)!;
        p
          ..strokeWidth = .9
          ..color = tone.withValues(
            alpha:
                ((.045 + .165 * m.pow(m.sin(v * m.pi), 2).toDouble()) * boost)
                    .clamp(0.0, .38),
          );
        canvas.drawRawPoints(ui.PointMode.polygon, _duneBuf, p);
      }
    } else if (kind == 1) {
      // 月晕: Breathing lunar corona rings + progress halo (full 9 rings + soft blur).
      final o = Offset(w / 2, h * .46);
      for (int j = 0; j < 9; j++) {
        final r = h * (.375 + .013 * j + .028 * m.sin(t * 3 + j * .28));
        final tone = Color.lerp(ink, accent, j / 16)!;
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.35
          ..color = tone.withValues(
            alpha: ((.045 + .032 * m.sin(j + t)) * boost).clamp(0.01, .2),
          )
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.2 + j * .7);
        canvas.drawCircle(o, r, p);
      }
      p
        ..style = PaintingStyle.fill
        ..maskFilter = null
        ..shader = ui.Gradient.radial(
          o,
          h * .58,
          [
            Colors.transparent,
            Color.lerp(ink, accent, .35)!.withValues(alpha: .048 * boost),
            Colors.transparent,
          ],
          [0, .68, 1],
        );
      canvas.drawCircle(o, h * .58, p);
      p.shader = null;
    } else if (kind == 2) {
      // 星尘: Multi-depth parallax starfield with soft nebula glow.
      for (int idx = 0; idx < stars.length; idx++) {
        final s = stars[idx];
        final speed = idx % 3 == 0 ? 2 : 1;
        final x = w * (s[0] + .022 * m.sin(t + s[1] * 14)),
            y = h * ((s[1] - (phase.value * speed) % 1 + 1) % 1);
        final fade =
            (((x / w - .5).abs() + (y / h - .45).abs() * .8) - .23).clamp(
              0.0,
              .25,
            ) *
            4;
        final tone = idx % 7 == 0 ? accent : ink;
        p.color = tone.withValues(
          alpha: (fade * (.26 + .22 * m.sin(t * 5 + s[3] * 14)) * boost).clamp(
            0.0,
            .75,
          ),
        );
        canvas.drawCircle(Offset(x, y), .45 + 1.35 * s[2], p);
      }
    } else if (kind == 4) {
      // 极光: Flowing northern-lights ribbons with soft translucent gradients (full 4x64, reusable Path).
      for (int band = 0; band < 4; band++) {
        _auroraPath.reset();
        final baseY = h * (.22 + band * .16);
        final amp = h * (.075 + band * .018) * (active ? 1.15 : 1.0);
        _auroraPath.moveTo(0, h);
        _auroraPath.lineTo(0, baseY);
        for (int i = 0; i <= 64; i++) {
          final u = i / 64;
          final y =
              baseY +
              amp * m.sin(u * 4.2 + t * (1 + band % 2) + band * 1.1) +
              amp * .48 * m.cos(u * 7.6 - t * 2 + band * 1.9);
          _auroraPath.lineTo(u * w, y);
        }
        _auroraPath.lineTo(w, h);
        _auroraPath.close();
        final c1 = _auroraPalette[band % _auroraPalette.length];
        final c2 = _auroraPalette[(band + 1) % _auroraPalette.length];
        p
          ..style = PaintingStyle.fill
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22)
          ..shader = ui.Gradient.linear(
            Offset(w * (.2 + .15 * m.sin(t + band)), baseY - amp),
            Offset(w * .6, h),
            [
              c1.withValues(alpha: (.13 - band * .018) * boost),
              c2.withValues(alpha: .045 * boost),
              Colors.transparent,
            ],
            [0.0, 0.48, 1.0],
          );
        canvas.drawPath(_auroraPath, p);
      }
      p
        ..shader = null
        ..maskFilter = null;
    } else if (kind == 5) {
      // 脉冲: Precision chronograph dial + sonar harmonic ripples.
      final o = Offset(w / 2, h * .46);
      final baseR = m.min(w, h) * .39;
      // Expanding sonar rings
      for (int k = 0; k < 4; k++) {
        final wave = (phase.value * (active ? 6 : 3) + k / 4) % 1.0;
        final r = baseR * (.62 + wave * .72);
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4 * (1 - wave) + .4
          ..color = Color.lerp(ink, accent, .45)!.withValues(
            alpha: ((1 - wave) * (1 - wave) * .18 * boost).clamp(0.0, .35),
          );
        canvas.drawCircle(o, r, p);
      }
      // Precision radial dial ticks
      const ticks = 72;
      for (int i = 0; i < ticks; i++) {
        final ang = -m.pi / 2 + (i / ticks) * m.pi * 2;
        final major = i % 6 == 0;
        final lit = progress > 0
            ? (i / ticks) <= progress
            : ((i / ticks - phase.value * 2) % 1.0).abs() < .14;
        final r1 = baseR * (major ? .94 : .965);
        final r2 = baseR * (major ? 1.015 : .995);
        p
          ..strokeWidth = major ? 1.6 : 1.0
          ..strokeCap = StrokeCap.round
          ..color = (lit ? Color.lerp(ink, accent, .5)! : ink).withValues(
            alpha: lit ? .34 * boost : .085,
          );
        canvas.drawLine(
          Offset(o.dx + m.cos(ang) * r1, o.dy + m.sin(ang) * r1),
          Offset(o.dx + m.cos(ang) * r2, o.dy + m.sin(ang) * r2),
          p,
        );
      }
    } else if (kind == 6) {
      // 萤火: Bioluminescent floating bokeh orbs along Lissajous trajectories.
      p
        ..style = PaintingStyle.fill
        ..maskFilter = null;
      for (final f in fireflies) {
        final paletteColor = _auroraPalette[f[4].toInt()];
        final tone = Color.lerp(ink, paletteColor, .68)!;
        final x = w * ((f[0] + .09 * m.sin(t + f[3])) % 1.0);
        final y = h * ((f[1] + .08 * m.cos(t * 2 + f[3] * 1.3)) % 1.0);
        final distCenter = ((x / w - .5).abs() + (y / h - .46).abs()).clamp(
          0.0,
          1.0,
        );
        final centerFade = (.25 + distCenter * .95).clamp(.25, 1.0);
        final pulse = .5 + .5 * m.sin(t * 4 + f[3] * 3);
        final radius = (3.0 + 13.0 * f[2]) * (.85 + .25 * pulse);
        final drawR = radius * 2.4;
        final a = ((.055 + .15 * pulse) * centerFade * boost).clamp(0.0, .34);
        final center = Offset(x, y);
        p.shader = ui.Gradient.radial(
          center,
          drawR,
          [tone.withValues(alpha: a), Colors.transparent],
        );
        canvas.drawCircle(center, drawR, p);
      }
      p.shader = null;
    } else if (kind == 7) {
      // 潮汐: Interference liquid ripples from twin harmonic sources.
      final sources = [
        Offset(w * (.32 + .06 * m.cos(t)), h * (.36 + .05 * m.sin(t))),
        Offset(w * (.68 + .06 * m.sin(t)), h * (.62 + .05 * m.cos(t))),
      ];
      final maxR = m.max(w, h) * .72;
      for (int sIdx = 0; sIdx < sources.length; sIdx++) {
        final center = sources[sIdx];
        final c = sIdx == 0
            ? Color.lerp(ink, const Color(0xff4a78e6), .38)!
            : Color.lerp(ink, const Color(0xff64748b), .38)!;
        for (int i = 0; i < 7; i++) {
          final u = ((phase.value * 3 + i / 7 + sIdx * .5) % 1.0);
          final r = 18 + maxR * u;
          final fade = m.sin(u * m.pi);
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.25
            ..color = c.withValues(
              alpha: (.11 * fade * fade * boost).clamp(0.0, .24),
            );
          canvas.drawCircle(center, r, p);
        }
      }
    } else if (kind == 8) {
      // 星轨: Tilted 3D celestial astrolabe orbits & luminous satellites.
      final o = Offset(w / 2, h * .46);
      final base = m.min(w, h) * .42;
      final tilts = [
        (-.32, 1.0, .38, 1),
        (.44, .84, .34, -2),
        (-.85, .72, .44, 2),
      ];
      for (int i = 0; i < tilts.length; i++) {
        final (rot, rxScale, ryScale, speed) = tilts[i];
        final rx = base * rxScale, ry = base * ryScale;
        final tone = Color.lerp(
          ink,
          _auroraPalette[i % _auroraPalette.length],
          .45,
        )!;
        canvas.save();
        canvas.translate(o.dx, o.dy);
        canvas.rotate(rot + .06 * m.sin(t + i));
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.15
          ..maskFilter = null
          ..color = tone.withValues(alpha: (.12 * boost).clamp(0.0, .25));
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2),
          p,
        );
        // Satellite orb
        final ang = t * speed + i * 2.1;
        final sat = Offset(m.cos(ang) * rx, m.sin(ang) * ry);
        p
          ..style = PaintingStyle.fill
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
          ..color = tone.withValues(alpha: .35 * boost);
        canvas.drawCircle(sat, 6.5, p);
        p
          ..maskFilter = null
          ..color = tone.withValues(alpha: .72);
        canvas.drawCircle(sat, 2.5, p);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(Field old) =>
      kind != old.kind ||
      ink != old.ink ||
      active != old.active ||
      rest != old.rest ||
      (progress - old.progress).abs() > .003;
}

class AmbientBackdrop extends StatelessWidget {
  final bool dark;
  final bool active;
  final bool rest;
  const AmbientBackdrop({
    super.key,
    required this.dark,
    this.active = false,
    this.rest = false,
  });

  @override
  Widget build(BuildContext context) {
    final primary = rest ? const Color(0xff3b8cc4) : const Color(0xff4a78e6);
    final secondary = const Color(0xff64748b);
    final tertiary = const Color(0xff526882);
    final alpha = dark ? (active ? .075 : .048) : (active ? .052 : .034);
    return IgnorePointer(
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 950,
          ),
          curve: Curves.easeInOutSine,
          tween: Tween(end: alpha),
          builder: (_, intensity, child) => CustomPaint(
            painter: _MeshBackdropPainter(
              primary,
              secondary,
              tertiary,
              intensity,
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _MeshBackdropPainter extends CustomPainter {
  final Color c1, c2, c3;
  final double alpha;
  _MeshBackdropPainter(this.c1, this.c2, this.c3, this.alpha);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final r = m.max(w, h) * .58;
    void orb(Offset center, Color color, double radius, double mult) {
      final p = Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius,
          [
            color.withValues(alpha: alpha * mult),
            color.withValues(alpha: alpha * mult * .35),
            Colors.transparent,
          ],
          const [0.0, 0.52, 1.0],
        );
      canvas.drawCircle(center, radius, p);
    }

    orb(Offset(w * .14, h * .16), c1, r * .92, 1.0);
    orb(Offset(w * .86, h * .82), c2, r * .88, .88);
    orb(Offset(w * .78, h * .18), c3, r * .68, .72);
  }

  @override
  bool shouldRepaint(_MeshBackdropPainter old) =>
      old.c1 != c1 || old.c2 != c2 || old.alpha != alpha;
}

class ClimaxBurst extends StatefulWidget {
  final int trigger;
  final Color color;
  const ClimaxBurst({super.key, required this.trigger, required this.color});
  @override
  State<ClimaxBurst> createState() => _ClimaxBurstState();
}

class _ClimaxBurstState extends State<ClimaxBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 920),
  );

  @override
  void didUpdateWidget(covariant ClimaxBurst oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger && widget.trigger > 0) {
      ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        if (!ctrl.isAnimating && ctrl.value == 0) {
          return const SizedBox.shrink();
        }
        return CustomPaint(
          size: Size.infinite,
          painter: _BurstPainter(
            Curves.easeOutQuart.transform(ctrl.value),
            widget.color,
          ),
        );
      },
    ),
  );
}

class _BurstPainter extends CustomPainter {
  final double v;
  final Color color;
  _BurstPainter(this.v, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (v <= 0 || v >= 1) return;
    final center = Offset(size.width / 2, size.height * .46);
    final maxR = m.min(size.width, size.height) * .56;
    final fade = (1 - v) * (1 - v);
    final accent = Color.lerp(color, const Color(0xff4a78e6), .42)!;

    // Central luminous flash
    final glow = Paint()
      ..shader = ui.Gradient.radial(
        center,
        maxR * (.35 + v * .55),
        [
          accent.withValues(alpha: .18 * fade),
          color.withValues(alpha: .06 * fade),
          Colors.transparent,
        ],
        const [0.0, 0.5, 1.0],
      );
    canvas.drawCircle(center, maxR * (.35 + v * .55), glow);

    // Expanding twin shockwave rings
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6 * (1 - v) + .6
      ..color = accent.withValues(alpha: (.42 * fade).clamp(0.0, 1.0));
    canvas.drawCircle(center, maxR * (.18 + v * .88), ringPaint);

    final innerV = ((v - .08) / .92).clamp(0.0, 1.0);
    if (innerV > 0) {
      ringPaint
        ..strokeWidth = 1.5 * (1 - innerV) + .4
        ..color = color.withValues(alpha: (.26 * fade).clamp(0.0, 1.0));
      canvas.drawCircle(center, maxR * (.12 + innerV * .68), ringPaint);
    }

    // Radial decelerating light sparks
    final sparkPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.0 * (1 - v * .6);
    const count = 24;
    for (int i = 0; i < count; i++) {
      final ang = (i / count) * m.pi * 2 + (i.isEven ? .08 : -.05);
      final dist = maxR * (.16 + v * (i.isEven ? .82 : .64));
      final tail = maxR * .07 * (1 - v);
      final tone = _auroraPalette[i % _auroraPalette.length];
      sparkPaint.color = Color.lerp(
        color,
        tone,
        .65,
      )!.withValues(alpha: (.52 * fade).clamp(0.0, 1.0));
      canvas.drawLine(
        Offset(
          center.dx + m.cos(ang) * (dist - tail),
          center.dy + m.sin(ang) * (dist - tail),
        ),
        Offset(center.dx + m.cos(ang) * dist, center.dy + m.sin(ang) * dist),
        sparkPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.v != v || old.color != color;
}

class ScaleMarks extends CustomPainter {
  final Color ink;
  final double progress;
  final bool active;
  final bool rest;
  ScaleMarks(this.ink, this.progress, {this.active = false, this.rest = false});

  @override
  void paint(Canvas c, Size size) {
    final p = Paint()..strokeCap = StrokeCap.round;
    final clamped = progress.clamp(0.0, 1.0);
    final accent = rest ? const Color(0xff3b8cc4) : const Color(0xff4a78e6);
    for (int i = 0; i <= 80; i++) {
      final u = i / 80;
      final x = size.width * u, y = size.height / 2;
      final d = i % 10 == 0
          ? 7.5
          : i % 5 == 0
          ? 5.0
          : 3.0;
      final passed = u <= clamped;
      final near = (u - clamped).abs() < .035 && active;
      final extra = near ? 2.2 * (1 - (u - clamped).abs() / .035) : 0.0;
      p
        ..strokeWidth = i % 10 == 0 ? 1.6 : 1.2
        ..color = (passed ? Color.lerp(ink, accent, .32)! : ink).withValues(
          alpha: passed ? .88 : .2,
        );
      c.drawLine(Offset(x, y - d - extra), Offset(x, y + d + extra), p);
    }
    final x = clamped * size.width;
    if (active) {
      c.drawCircle(
        Offset(x, size.height / 2),
        10,
        Paint()
          ..color = accent.withValues(alpha: .28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
    }
    c.drawLine(
      Offset(x, 1),
      Offset(x, size.height - 1),
      p
        ..strokeWidth = 3.2
        ..color = active ? Color.lerp(ink, accent, .38)! : ink,
    );
  }

  @override
  bool shouldRepaint(ScaleMarks old) =>
      ink != old.ink ||
      progress != old.progress ||
      active != old.active ||
      rest != old.rest;
}
