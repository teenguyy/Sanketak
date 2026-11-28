import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/kit.dart';
import '../ui/theme.dart';

/// Shown once, right after the first login on this phone.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.name, required this.onDone});
  final String name;
  final VoidCallback onDone;

  static const _key = 'intro_done_v1';
  static Future<bool> seen() async => (await SharedPreferences.getInstance()).getBool(_key) ?? false;
  static Future<void> markSeen() async => (await SharedPreferences.getInstance()).setBool(_key, true);

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _Slide {
  const _Slide(this.icon, this.color, this.bg, this.title, this.text, this.points);
  final IconData icon;
  final Color color;
  final Color bg;
  final String title;
  final String text;
  final List<(IconData, String)> points;
}

class _IntroScreenState extends State<IntroScreen> {
  final _pages = PageController();
  int _index = 0;

  late final List<_Slide> _slides = [
    _Slide(
      Icons.car_crash_rounded,
      C.red,
      C.redSoft,
      'Crash? Help is on the way.',
      'The module on the vehicle senses a crash or a fall the moment it happens.',
      const [
        (Icons.timer_outlined, '15 seconds to tap "I\'m OK" if it was a false alarm'),
        (Icons.volume_up_rounded, 'Buzzer and light on the vehicle draw attention'),
        (Icons.call_rounded, 'One tap to call 112 or the rider'),
      ],
    ),
    _Slide(
      Icons.near_me_rounded,
      C.accent,
      C.accentSoft,
      'Family gets the location',
      'If nobody cancels, your family and emergency contacts are alerted on Telegram — with a live map pin.',
      const [
        (Icons.notifications_active_outlined, 'Works even when this app is closed'),
        (Icons.group_outlined, 'Up to 5 emergency contacts per vehicle'),
        (Icons.timer_off_outlined, 'Optional reminder if no one responds'),
      ],
    ),
    _Slide(
      Icons.speed_rounded,
      C.green,
      C.greenSoft,
      'Every ride, live',
      'Speed, lean angle and GPS update every few seconds. Each ride gets a safety score.',
      const [
        (Icons.route_rounded, 'Trips recorded automatically, on a map'),
        (Icons.emoji_events_outlined, 'Score out of 100: brakes, turns, speed'),
        (Icons.lock_outline_rounded, 'Parked mode alerts you if the vehicle moves'),
      ],
    ),
  ];

  int get _count => _slides.length + 1; // + welcome page

  Future<void> _finish() async {
    HapticFeedback.mediumImpact();
    await IntroScreen.markSeen();
    widget.onDone();
  }

  void _next() {
    if (_index == _count - 1) {
      _finish();
    } else {
      _pages.nextPage(duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _index == _count - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
            child: Row(children: [
              const BrandMark(size: 30, withName: false),
              const SizedBox(width: 10),
              const Text('Sanketak', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, letterSpacing: -0.3)),
              const Spacer(),
              AnimatedOpacity(
                opacity: last ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: TextButton(
                  onPressed: last ? null : _finish,
                  child: const Text('Skip', style: TextStyle(color: C.muted)),
                ),
              ),
            ]),
          ),
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (i) {
                HapticFeedback.selectionClick();
                setState(() => _index = i);
              },
              children: [
                _Welcome(name: widget.name),
                for (final s in _slides) _SlideView(slide: s),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < _count; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _index ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i == _index ? C.text : C.line,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
              ]),
              const SizedBox(height: S.xl),
              FilledButton(
                onPressed: _next,
                style: last ? FilledButton.styleFrom(backgroundColor: C.accent) : null,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    _index == 0 ? 'Show me how it works' : (last ? "Let's ride safe" : 'Next'),
                    key: ValueKey(_index == 0 ? 0 : (last ? 2 : 1)),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.name});
  final String name;
  @override
  Widget build(BuildContext context) {
    final first = name.trim().split(' ').first;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.7, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.elasticOut,
          builder: (context, v, child) => Transform.scale(scale: v, child: child),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(40),
              boxShadow: const [BoxShadow(color: Color(0x33FF5A1F), blurRadius: 40, offset: Offset(0, 16))],
            ),
            child: const BrandMark(size: 132, withName: false),
          ),
        ),
        const SizedBox(height: S.xxl),
        FadeIn(
          delay: 120,
          child: Text(
            first.isEmpty ? 'Welcome to Sanketak' : 'Welcome, $first',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8),
          ),
        ),
        const SizedBox(height: S.md),
        const FadeIn(
          delay: 220,
          child: Text(
            'Sanketak means "the one who gives the signal".\nIt watches every ride and signals your family the moment something goes wrong.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15.5, color: C.muted, height: 1.5),
          ),
        ),
      ]),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});
  final _Slide slide;
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: S.xl),
        Center(
          child: Container(
            width: 148,
            height: 148,
            decoration: BoxDecoration(color: slide.bg, shape: BoxShape.circle),
            child: Center(
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(color: slide.color, shape: BoxShape.circle),
                child: Icon(slide.icon, color: Colors.white, size: 46),
              ),
            ),
          ),
        ),
        const SizedBox(height: S.xxl),
        Text(slide.title, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: -0.7)),
        const SizedBox(height: S.sm),
        Text(slide.text, style: const TextStyle(fontSize: 15.5, color: C.muted, height: 1.45)),
        const SizedBox(height: S.xl),
        for (final (icon, text) in slide.points)
          Padding(
            padding: const EdgeInsets.only(bottom: S.md),
            child: Row(children: [
              IconBubble(icon, size: 38, color: slide.color, bg: slide.bg),
              const SizedBox(width: S.md),
              Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.3))),
            ]),
          ),
      ]),
    );
  }
}
