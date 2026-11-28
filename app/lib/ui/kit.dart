import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import 'theme.dart';

// ------------------------------------------------------------------ formatting

String fmtDuration(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  if (h > 0) return '${h}h ${m}m';
  if (m > 0) return '${m}m ${s % 60}s';
  return '${s}s';
}

String fmtAgo(DateTime? t) {
  if (t == null) return 'never';
  final sec = DateTime.now().difference(t).inSeconds;
  if (sec < 5) return 'just now';
  if (sec < 60) return '${sec}s ago';
  if (sec < 3600) return '${sec ~/ 60} min ago';
  if (sec < 86400) return '${sec ~/ 3600} h ago';
  return fmtDate(t);
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String fmtDate(DateTime t) {
  final hh = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final mm = t.minute.toString().padLeft(2, '0');
  return '${t.day} ${_months[t.month - 1]}, $hh:$mm ${t.hour < 12 ? 'am' : 'pm'}';
}

String fmtCoord(double v) => v.toStringAsFixed(5);

// ------------------------------------------------------------------ actions

Future<void> openUrl(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) toast(context, 'Could not open that on this phone');
}

Future<void> callNumber(BuildContext context, String phone) =>
    openUrl(context, 'tel:${phone.replaceAll(RegExp(r'[^\d+]'), '')}');

String mapsUrl(double lat, double lng) => 'https://maps.google.com/?q=$lat,$lng';

/// Digits only, with India's 91 added to plain 10-digit numbers.
String waNumber(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  return digits.length == 10 ? '91$digits' : digits.replaceFirst(RegExp(r'^0+'), '');
}

/// The same accident message the server sends, for sending by hand.
String accidentMessage({required Device device, required AlertItem alert}) {
  final what = alert.kind == 'fall' ? 'had a vehicle fall' : 'may have had an accident';
  final lines = <String>[
    '${alert.isDemo ? '[DEMO] ' : ''}🚨 SANKETAK ACCIDENT ALERT',
    '${device.rider} $what at ${fmtDate(alert.createdAt)}.',
    if (alert.impactG != null) 'Impact: ${alert.impactG!.toStringAsFixed(1)} g.',
    if (alert.hasLocation) 'Location: ${mapsUrl(alert.lat!, alert.lng!)}',
    if (device.riderPhone != null && device.riderPhone!.isNotEmpty) "Rider's phone: ${device.riderPhone}",
    'Please call them or emergency services (112) right away.',
  ];
  return lines.join('\n');
}

String smsLink(List<String> phones, String text) {
  final to = phones.map((p) => p.replaceAll(RegExp(r'[^\d+]'), '')).join(',');
  return 'sms:$to?body=${Uri.encodeComponent(text)}';
}

String whatsappLink(String phone, String text) => 'https://wa.me/${waNumber(phone)}?text=${Uri.encodeComponent(text)}';

void toast(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? C.red : C.text,
      duration: const Duration(seconds: 3),
    ));
}

Future<void> copyText(BuildContext context, String text, String what) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) toast(context, '$what copied');
}

// ------------------------------------------------------------------ building blocks

/// The one card style of the app: white, hairline border, large radius.
class SCard extends StatelessWidget {
  const SCard({super.key, required this.child, this.padding = const EdgeInsets.all(S.lg), this.onTap, this.color});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(S.radius);
    return Material(
      color: color ?? C.card,
      shape: RoundedRectangleBorder(borderRadius: radius, side: const BorderSide(color: C.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, S.xl, 4, S.sm),
      child: Row(children: [
        Expanded(
          child: Text(text.toUpperCase(),
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: C.muted)),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = C.muted, this.bg = C.soft, this.dot = false, this.icon});
  final String text;
  final Color color;
  final Color bg;
  final bool dot;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) ...[
          Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
        ],
        if (icon != null) ...[Icon(icon, size: 13, color: color), const SizedBox(width: 5)],
        Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }
}

/// Round icon in a soft circle, used in list rows.
class IconBubble extends StatelessWidget {
  const IconBubble(this.icon, {super.key, this.color = C.text, this.bg = C.soft, this.size = 40});
  final IconData icon;
  final Color color;
  final Color bg;
  final double size;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: Icon(icon, color: color, size: size * 0.48),
    );
  }
}

/// A small number + label block.
class Stat extends StatelessWidget {
  const Stat({super.key, required this.value, required this.label, this.color = C.text});
  final String value;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(value,
          style: TextStyle(
              fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: color,
              fontFeatures: const [FontFeature.tabularFigures()])),
      const SizedBox(height: 2),
      Text(label, style: const TextStyle(fontSize: 12, color: C.muted)),
    ]);
  }
}

/// A tappable settings-style row.
class RowTile extends StatelessWidget {
  const RowTile({super.key, required this.icon, required this.title, this.subtitle, this.trailing, this.onTap, this.iconColor = C.text, this.iconBg = C.soft});
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color iconColor;
  final Color iconBg;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          IconBubble(icon, color: iconColor, bg: iconBg),
          const SizedBox(width: S.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ]),
          ),
          if (trailing != null) trailing! else if (onTap != null) const Icon(Icons.chevron_right_rounded, color: C.faint),
        ]),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.text, this.action});
  final IconData icon;
  final String title;
  final String text;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(children: [
        IconBubble(icon, size: 56, color: C.muted),
        const SizedBox(height: S.lg),
        Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(text, style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
        if (action != null) ...[const SizedBox(height: S.lg), action!],
      ]),
    );
  }
}

class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.wifi_off_rounded,
      title: "Couldn't load",
      text: message,
      action: OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
    );
  }
}

/// Fades and slides children in, for smooth first paint.
class FadeIn extends StatelessWidget {
  const FadeIn({super.key, required this.child, this.delay = 0});
  final Widget child;
  final int delay;
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + delay),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 12), child: child),
      ),
      child: child,
    );
  }
}

/// A number that animates smoothly to its new value.
class AnimatedNumber extends StatelessWidget {
  const AnimatedNumber({super.key, required this.value, required this.style, this.decimals = 0});
  final double value;
  final TextStyle style;
  final int decimals;
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(v.toStringAsFixed(decimals), style: style),
    );
  }
}

/// The app's mark: a signal dot with two rings.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40, this.withName = true});
  final double size;
  final bool withName;
  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: C.text, borderRadius: BorderRadius.circular(size * 0.3)),
        child: Icon(Icons.sensors_rounded, color: C.accent, size: size * 0.55),
      ),
      if (withName) ...[
        SizedBox(height: size * 0.25),
        Text('Sanketak',
            style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: C.text)),
      ],
    ]);
  }
}

// ------------------------------------------------------------------ painters

/// Circular score (0-100).
class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.score, this.size = 64, this.stroke = 6});
  final int score;
  final double size;
  final double stroke;
  @override
  Widget build(BuildContext context) {
    final color = C.forScore(score);
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: score / 100),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => CustomPaint(
          painter: _RingPainter(progress: t, color: color, stroke: stroke),
          child: Center(
            child: Text('$score',
                style: TextStyle(fontSize: size * 0.32, fontWeight: FontWeight.w800, color: color, letterSpacing: -0.5)),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color, required this.stroke, this.track = C.soft});
  final double progress;
  final Color color;
  final double stroke;
  final Color track;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(r, 0, math.pi * 2, false, base);
    final fg = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * progress.clamp(0, 1), false, fg);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color;
}

/// Countdown ring for the "I'm OK" window (progress 1 → 0).
class CountdownRing extends StatelessWidget {
  const CountdownRing({super.key, required this.progress, required this.child, this.size = 200});
  final double progress;
  final Widget child;
  final double size;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(progress: progress, color: Colors.white, stroke: 10, track: const Color(0x33FFFFFF)),
        child: Center(child: child),
      ),
    );
  }
}

/// Trip route drawn on OpenStreetMap tiles, coloured by speed
/// (green = within limit, orange = over the limit).
class RouteSketch extends StatelessWidget {
  const RouteSketch({super.key, required this.points, required this.speedLimit, this.height = 200});
  final List<TripPoint> points;
  final int speedLimit;
  final double height;

  static const _tile = 256.0;
  static const _pad = 28.0;
  static double _wx(double lng, int z) => (lng + 180) / 360 * _tile * math.pow(2, z);
  static double _wy(double lat, int z) {
    final r = lat * math.pi / 180;
    return (1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * _tile * math.pow(2, z);
  }

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) {
      return Container(
        height: height,
        decoration: BoxDecoration(color: C.soft, borderRadius: BorderRadius.circular(18)),
        child: const Center(child: Text('Not enough GPS points to draw the route', style: TextStyle(color: C.muted))),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: height,
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth, h = height;
          double minLat = points.first.lat, maxLat = minLat, minLng = points.first.lng, maxLng = minLng;
          for (final p in points) {
            minLat = math.min(minLat, p.lat);
            maxLat = math.max(maxLat, p.lat);
            minLng = math.min(minLng, p.lng);
            maxLng = math.max(maxLng, p.lng);
          }
          var z = 18;
          while (z > 2 &&
              (_wx(maxLng, z) - _wx(minLng, z) > w - 2 * _pad || _wy(minLat, z) - _wy(maxLat, z) > h - 2 * _pad)) {
            z--;
          }
          final cx = (_wx(minLng, z) + _wx(maxLng, z)) / 2;
          final cy = (_wy(minLat, z) + _wy(maxLat, z)) / 2;
          final left = cx - w / 2, top = cy - h / 2;
          final n = math.pow(2, z).toInt();
          final tiles = <Widget>[];
          for (var tx = (left / _tile).floor(); tx <= ((left + w) / _tile).floor(); tx++) {
            for (var ty = (top / _tile).floor(); ty <= ((top + h) / _tile).floor(); ty++) {
              if (ty < 0 || ty >= n) continue;
              final wx = ((tx % n) + n) % n;
              tiles.add(Positioned(
                left: tx.toDouble() * _tile - left,
                top: ty.toDouble() * _tile - top,
                width: _tile,
                height: _tile,
                child: Image.network(
                  'https://tile.openstreetmap.org/$z/$wx/$ty.png',
                  headers: const {'User-Agent': 'Sanketak/2.0 (college road-safety project)'},
                  fit: BoxFit.fill,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ));
            }
          }
          final xy = [for (final p in points) Offset(_wx(p.lng, z) - left, _wy(p.lat, z) - top)];
          return Stack(children: [
            Positioned.fill(child: Container(color: C.soft)),
            ...tiles,
            Positioned.fill(child: CustomPaint(painter: _RoutePainter(xy, points, speedLimit))),
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xD9FFFFFF), borderRadius: BorderRadius.circular(6)),
                child: const Text('© OpenStreetMap', style: TextStyle(fontSize: 10, color: C.muted)),
              ),
            ),
          ]);
        }),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter(this.xy, this.points, this.limit);
  final List<Offset> xy;
  final List<TripPoint> points;
  final int limit;
  @override
  void paint(Canvas canvas, Size size) {
    final halo = Paint()
      ..color = Colors.white
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final path = Path()..moveTo(xy.first.dx, xy.first.dy);
    for (final o in xy.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path, halo);
    for (var i = 1; i < xy.length; i++) {
      canvas.drawLine(
        xy[i - 1],
        xy[i],
        Paint()
          ..color = points[i].speedKmh > limit ? C.accent : C.green
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.drawCircle(xy.first, 8, Paint()..color = Colors.white);
    canvas.drawCircle(xy.first, 8, Paint()..color = C.text..style = PaintingStyle.stroke..strokeWidth = 3);
    canvas.drawCircle(xy.last, 9, Paint()..color = C.text);
    canvas.drawCircle(xy.last, 3.5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
