import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'contacts_screen.dart';

/// Live screen: speed, tilt, GPS, current trip and quick actions.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.dashboard, required this.onRefresh, required this.onOpenAlert});
  final ValueNotifier<Dashboard?> dashboard;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenAlert;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Dashboard?>(
      valueListenable: dashboard,
      builder: (context, d, _) {
        if (d == null) {
          return const Center(child: CircularProgressIndicator(color: C.text, strokeWidth: 2.5));
        }
        final dev = d.device;
        final alert = d.openAlert;
        return RefreshIndicator(
          color: C.text,
          onRefresh: onRefresh,
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 32),
            children: [
              _Header(device: dev),
              if (alert != null && alert.isOpen) ...[
                const SizedBox(height: S.lg),
                _AlertBanner(alert: alert, onTap: alert.isAccident ? onOpenAlert : null),
              ],
              _SafetyChecklist(device: dev),
              const SizedBox(height: S.lg),
              FadeIn(child: _SpeedCard(device: dev)),
              const SizedBox(height: S.md),
              FadeIn(
                delay: 60,
                child: IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(child: _TiltCard(device: dev)),
                    const SizedBox(width: S.md),
                    Expanded(child: _GpsCard(device: dev)),
                  ]),
                ),
              ),
              const SizedBox(height: S.md),
              FadeIn(delay: 120, child: _TripCard(trip: d.activeTrip)),
              const SectionLabel('Quick actions'),
              FadeIn(delay: 160, child: _QuickActions(device: dev, onChanged: onRefresh)),
            ],
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.device});
  final Device device;
  @override
  Widget build(BuildContext context) {
    final Widget status = device.demoRunning
        ? const Pill('Demo ride', color: C.accent, bg: C.accentSoft, dot: true)
        : device.online
            ? const Pill('Online', color: C.green, bg: C.greenSoft, dot: true)
            : Pill('Offline · ${fmtAgo(device.lastSeenAt)}', dot: true, color: C.faint);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(device.name, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 2),
          Text('Rider · ${device.rider}', style: const TextStyle(color: C.muted)),
        ]),
      ),
      Padding(padding: const EdgeInsets.only(top: 6), child: status),
    ]);
  }
}

class _AlertBanner extends StatelessWidget {
  const _AlertBanner({required this.alert, this.onTap});
  final AlertItem alert;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final accident = alert.isAccident;
    return SCard(
      color: accident ? C.red : C.amberSoft,
      onTap: onTap,
      child: Row(children: [
        IconBubble(accident ? Icons.emergency_rounded : Icons.lock_open_rounded,
            color: accident ? C.red : C.amber, bg: accident ? Colors.white : Colors.white),
        const SizedBox(width: S.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${alert.isDemo ? 'Demo · ' : ''}${alert.title}',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: accident ? Colors.white : C.text)),
            const SizedBox(height: 2),
            Text(
              accident
                  ? (alert.status == 'pending' ? 'Waiting for "I\'m OK" · tap to open' : 'Contacts alerted · tap to open')
                  : fmtAgo(alert.createdAt),
              style: TextStyle(fontSize: 13, color: accident ? const Color(0xDDFFFFFF) : C.muted),
            ),
          ]),
        ),
        if (accident) const Icon(Icons.chevron_right_rounded, color: Colors.white),
      ]),
    );
  }
}

class _SpeedCard extends StatelessWidget {
  const _SpeedCard({required this.device});
  final Device device;
  @override
  Widget build(BuildContext context) {
    final speed = device.lastSpeedKmh;
    final limit = device.speedLimitKmh;
    final over = speed > limit;
    final ratio = (speed / math.max(limit * 1.4, 1)).clamp(0.0, 1.0).toDouble();
    final color = over ? C.red : C.text;
    return SCard(
      padding: const EdgeInsets.fromLTRB(S.xl, S.xl, S.xl, S.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('Speed', style: TextStyle(color: C.muted, fontWeight: FontWeight.w600)),
          const Spacer(),
          if (over) const Pill('Over limit', color: C.red, bg: C.redSoft, icon: Icons.warning_amber_rounded),
        ]),
        const SizedBox(height: S.sm),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          AnimatedNumber(
            value: speed,
            style: TextStyle(
              fontSize: 76,
              height: 1,
              fontWeight: FontWeight.w800,
              letterSpacing: -3,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 6),
          const Text('km/h', style: TextStyle(fontSize: 16, color: C.muted, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: S.lg),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: Stack(children: [
            Container(height: 8, color: C.soft),
            AnimatedFractionallySizedBox(
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              widthFactor: ratio,
              child: Container(height: 8, color: over ? C.red : C.accent),
            ),
            // Limit marker
            Positioned.fill(
              child: Align(
                alignment: Alignment(-1 + 2 * (1 / 1.4), 0),
                child: Container(width: 2, height: 8, color: C.text),
              ),
            ),
          ]),
        ),
        const SizedBox(height: S.sm),
        Text('Limit $limit km/h', style: const TextStyle(fontSize: 12.5, color: C.muted)),
      ]),
    );
  }
}

class _TiltCard extends StatelessWidget {
  const _TiltCard({required this.device});
  final Device device;
  @override
  Widget build(BuildContext context) {
    final roll = device.lastRoll;
    final pitch = device.lastPitch;
    final danger = roll.abs() >= device.tiltThresholdDeg || pitch.abs() >= device.tiltThresholdDeg;
    return SCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Tilt', style: TextStyle(color: C.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: S.md),
        Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: roll.clamp(-90.0, 90.0).toDouble() * math.pi / 180),
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutCubic,
            builder: (context, a, child) => Transform.rotate(angle: a, child: child),
            child: Icon(Icons.two_wheeler_rounded, size: 44, color: danger ? C.red : C.text),
          ),
        ),
        const SizedBox(height: S.md),
        Row(children: [
          Expanded(child: Stat(value: '${roll.round()}°', label: 'Lean', color: danger ? C.red : C.text)),
          Expanded(child: Stat(value: '${pitch.round()}°', label: 'Pitch')),
        ]),
      ]),
    );
  }
}

class _GpsCard extends StatelessWidget {
  const _GpsCard({required this.device});
  final Device device;
  @override
  Widget build(BuildContext context) {
    final has = device.hasLocation;
    return SCard(
      onTap: has ? () => openUrl(context, mapsUrl(device.lastLat!, device.lastLng!)) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('Location', style: TextStyle(color: C.muted, fontWeight: FontWeight.w600)),
          const Spacer(),
          Icon(Icons.satellite_alt_rounded, size: 16, color: device.gpsFix ? C.green : C.faint),
        ]),
        const SizedBox(height: S.md),
        if (has) ...[
          Text(fmtCoord(device.lastLat!),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, fontFeatures: [FontFeature.tabularFigures()])),
          Text(fmtCoord(device.lastLng!),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, fontFeatures: [FontFeature.tabularFigures()])),
        ] else
          const Text('No GPS fix yet', style: TextStyle(fontWeight: FontWeight.w600)),
        const Spacer(),
        const SizedBox(height: S.md),
        Text(device.gpsFix ? '${device.satellites} satellites' : 'Searching…', style: const TextStyle(fontSize: 12.5, color: C.muted)),
        if (has) ...[
          const SizedBox(height: 2),
          const Text('Open in Maps ↗', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.accent)),
        ],
      ]),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip});
  final Trip? trip;
  @override
  Widget build(BuildContext context) {
    final t = trip;
    if (t == null) {
      return const SCard(
        child: Row(children: [
          IconBubble(Icons.local_parking_rounded, color: C.muted),
          SizedBox(width: S.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('No trip right now', style: TextStyle(fontWeight: FontWeight.w700)),
              SizedBox(height: 2),
              Text('A trip starts automatically when the vehicle moves.', style: TextStyle(fontSize: 12.5, color: C.muted)),
            ]),
          ),
        ]),
      );
    }
    return SCard(
      child: Row(children: [
        ScoreRing(score: t.score, size: 56, stroke: 5),
        const SizedBox(width: S.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Trip in progress', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: S.sm),
            Row(children: [
              Expanded(child: Stat(value: t.distanceKm.toStringAsFixed(1), label: 'km')),
              Expanded(child: Stat(value: fmtDuration(t.movingSeconds), label: 'moving')),
              Expanded(child: Stat(value: '${t.maxSpeedKmh.round()}', label: 'top km/h')),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _QuickActions extends StatefulWidget {
  const _QuickActions({required this.device, required this.onChanged});
  final Device device;
  final Future<void> Function() onChanged;
  @override
  State<_QuickActions> createState() => _QuickActionsState();
}

class _QuickActionsState extends State<_QuickActions> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    HapticFeedback.lightImpact();
    try {
      await action();
      if (mounted) toast(context, done);
      await widget.onChanged();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (_) {
      if (mounted) toast(context, 'No internet connection?', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editLcd() async {
    final ctrl = TextEditingController(text: widget.device.lcdMessage ?? '');
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Message on the LCD', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('Shown on the module screen. 16 characters max.', style: TextStyle(color: C.muted)),
          const SizedBox(height: S.lg),
          TextField(controller: ctrl, maxLength: 16, autofocus: true, decoration: const InputDecoration(hintText: 'Ride safe!')),
          const SizedBox(height: S.sm),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Send to LCD')),
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Clear message')),
        ]),
      ),
    );
    if (text == null) return;
    await _run(
      () => Api.instance.updateDevice(widget.device.id, {'lcdMessage': text.isEmpty ? null : text}),
      text.isEmpty ? 'LCD message cleared' : 'Sent to the LCD',
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.device;
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: S.md,
      crossAxisSpacing: S.md,
      childAspectRatio: 1.55,
      children: [
        _Action(
          icon: Icons.volume_up_rounded,
          title: 'Find vehicle',
          subtitle: 'Beep the buzzer',
          onTap: () => _run(() => Api.instance.buzz(d.id), 'The module will beep on its next check-in'),
        ),
        _Action(
          icon: d.parkedMode ? Icons.lock_rounded : Icons.lock_open_rounded,
          title: 'Parked mode',
          subtitle: d.parkedMode ? 'On · alerts if moved' : 'Off',
          active: d.parkedMode,
          onTap: () => _run(
            () => Api.instance.updateDevice(d.id, {'parkedMode': !d.parkedMode}),
            d.parkedMode ? 'Parked mode off' : 'Parked mode on — you\'ll be alerted if it moves',
          ),
        ),
        _Action(
          icon: Icons.short_text_rounded,
          title: 'LCD message',
          subtitle: (d.lcdMessage ?? '').isEmpty ? 'Show a note' : d.lcdMessage!,
          onTap: _editLcd,
        ),
        _Action(
          icon: Icons.play_arrow_rounded,
          title: 'Demo ride',
          subtitle: d.demoRunning ? 'Running…' : '3 min with a crash',
          active: d.demoRunning,
          onTap: d.demoRunning
              ? null
              : () => _run(() => Api.instance.startDemo(d.id), 'Demo ride started — watch the Live screen'),
        ),
      ],
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.title, required this.subtitle, this.onTap, this.active = false});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool active;
  @override
  Widget build(BuildContext context) {
    return SCard(
      onTap: onTap,
      color: active ? C.text : C.card,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: active ? C.accent : C.text, size: 22),
        const Spacer(),
        Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: active ? Colors.white : C.text)),
        const SizedBox(height: 2),
        Text(subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: active ? const Color(0xB3FFFFFF) : C.muted)),
      ]),
    );
  }
}

/// Shows what is still missing for accident alerts to go out on their own.
/// Hidden once at least one emergency contact has auto WhatsApp linked.
class _SafetyChecklist extends StatefulWidget {
  const _SafetyChecklist({required this.device});
  final Device device;
  @override
  State<_SafetyChecklist> createState() => _SafetyChecklistState();
}

class _SafetyChecklistState extends State<_SafetyChecklist> {
  ContactsData? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await Api.instance.contacts(widget.device.id);
      if (mounted) setState(() => _data = data);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant _SafetyChecklist old) {
    super.didUpdateWidget(old);
    if (old.device.guardianTelegram != widget.device.guardianTelegram) _load();
  }

  Future<void> _openContacts() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ContactsScreen(device: widget.device)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) return const SizedBox.shrink();
    final list = data.contacts;
    final reached = list.where(data.reaches).length;
    final guardianOk = widget.device.guardianTelegram;
    if (reached > 0 && guardianOk) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: S.lg),
      child: FadeIn(
        child: SCard(
          color: C.accentSoft,
          onTap: _openContacts,
          child: Row(children: [
            const IconBubble(Icons.chat_bubble_outline_rounded, color: C.accent, bg: Colors.white),
            const SizedBox(width: S.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Finish setup so alerts go out automatically',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  !guardianOk
                      ? 'Connect your Telegram (Settings) to get ride and crash alerts on this phone, even with the app closed.'
                      : list.isEmpty
                          ? 'Add emergency contacts and connect their Telegram.'
                          : '$reached of ${list.length} contacts connected on Telegram. Tap to send them their link.',
                  style: const TextStyle(fontSize: 12.5, color: C.muted),
                ),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: C.accent),
          ]),
        ),
      ),
    );
  }
}
