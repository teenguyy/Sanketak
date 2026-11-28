import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';

class TripsScreen extends StatefulWidget {
  const TripsScreen({super.key, required this.deviceId, required this.speedLimit});
  final int deviceId;
  final int speedLimit;
  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  TripsData? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await Api.instance.trips(widget.deviceId);
      if (mounted) setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.message : 'No internet connection?');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return RefreshIndicator(
      color: C.text,
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 32),
        children: [
          Text('Trips', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 2),
          const Text('Every ride, scored out of 100.', style: TextStyle(color: C.muted)),
          const SizedBox(height: S.lg),
          if (_error != null && d == null)
            ErrorRetry(message: _error!, onRetry: _load)
          else if (d == null)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator(color: C.text, strokeWidth: 2.5)),
            )
          else if (d.trips.isEmpty)
            const EmptyState(
              icon: Icons.route_rounded,
              title: 'No trips yet',
              text: 'Trips are recorded automatically when the vehicle moves. Try a demo ride from the Live tab.',
            )
          else ...[
            FadeIn(
              child: SCard(
                child: Row(children: [
                  ScoreRing(score: (d.avgScore ?? 100).round(), size: 64),
                  const SizedBox(width: S.lg),
                  Expanded(child: Stat(value: '${d.tripCount}', label: 'trips')),
                  Expanded(child: Stat(value: d.totalKm.toStringAsFixed(1), label: 'km')),
                  Expanded(child: Stat(value: fmtDuration(d.totalMovingSeconds), label: 'riding')),
                ]),
              ),
            ),
            const SectionLabel('History'),
            for (var i = 0; i < d.trips.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: S.sm),
                child: FadeIn(
                  delay: (i * 40).clamp(0, 300).toInt(),
                  child: _TripRow(
                    trip: d.trips[i],
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => TripDetailScreen(tripId: d.trips[i].id, speedLimit: widget.speedLimit),
                    )),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _TripRow extends StatelessWidget {
  const _TripRow({required this.trip, required this.onTap});
  final Trip trip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return SCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        ScoreRing(score: trip.score, size: 46, stroke: 4),
        const SizedBox(width: S.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(fmtDate(trip.startedAt),
                    overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (trip.active) ...[const SizedBox(width: 6), const Pill('Live', color: C.green, bg: C.greenSoft, dot: true)],
              if (trip.isDemo) ...[const SizedBox(width: 6), const Pill('Demo')],
            ]),
            const SizedBox(height: 3),
            Text(
              '${trip.distanceKm.toStringAsFixed(1)} km · ${fmtDuration(trip.movingSeconds)} · top ${trip.maxSpeedKmh.round()} km/h',
              style: const TextStyle(fontSize: 12.5, color: C.muted),
            ),
          ]),
        ),
        const Icon(Icons.chevron_right_rounded, color: C.faint),
      ]),
    );
  }
}

class TripDetailScreen extends StatefulWidget {
  const TripDetailScreen({super.key, required this.tripId, required this.speedLimit});
  final int tripId;
  final int speedLimit;
  @override
  State<TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends State<TripDetailScreen> {
  TripDetail? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await Api.instance.tripDetail(widget.tripId);
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.message : 'No internet connection?');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(title: Text(d == null ? 'Trip' : fmtDate(d.trip.startedAt))),
      body: d == null
          ? (_error != null
              ? ErrorRetry(message: _error!, onRetry: _load)
              : const Center(child: CircularProgressIndicator(color: C.text, strokeWidth: 2.5)))
          : ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
              FadeIn(child: RouteSketch(points: d.points, speedLimit: widget.speedLimit, height: 230)),
              const SizedBox(height: S.sm),
              const Row(children: [
                _Legend(color: C.green, text: 'Within limit'),
                SizedBox(width: S.lg),
                _Legend(color: C.accent, text: 'Over limit'),
              ]),
              const SizedBox(height: S.lg),
              SCard(
                child: Column(children: [
                  Row(children: [
                    ScoreRing(score: d.trip.score, size: 72, stroke: 6),
                    const SizedBox(width: S.lg),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_verdict(d.trip.score), style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 2),
                        const Text('Driving score', style: TextStyle(color: C.muted, fontSize: 13)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: S.lg),
                  const Divider(),
                  const SizedBox(height: S.lg),
                  Row(children: [
                    Expanded(child: Stat(value: d.trip.distanceKm.toStringAsFixed(1), label: 'km')),
                    Expanded(child: Stat(value: fmtDuration(d.trip.movingSeconds), label: 'moving')),
                    Expanded(child: Stat(value: '${d.trip.maxSpeedKmh.round()}', label: 'top km/h')),
                  ]),
                ]),
              ),
              const SectionLabel('What affected the score'),
              SCard(
                padding: const EdgeInsets.symmetric(horizontal: S.lg, vertical: S.sm),
                child: Column(children: [
                  _Penalty(icon: Icons.south_rounded, label: 'Harsh braking', count: d.trip.harshBrakes, each: ScoreRules.harshBrake),
                  _Penalty(icon: Icons.north_rounded, label: 'Hard acceleration', count: d.trip.harshAccels, each: ScoreRules.harshAccel),
                  _Penalty(icon: Icons.turn_sharp_right_rounded, label: 'Sharp turns', count: d.trip.sharpTurns, each: ScoreRules.sharpTurn),
                  _Penalty(
                    icon: Icons.speed_rounded,
                    label: 'Overspeeding (minutes)',
                    count: (d.trip.overspeedSeconds / 60).ceil(),
                    each: ScoreRules.overspeedMinute,
                  ),
                ]),
              ),
            ]),
    );
  }

  String _verdict(int s) => s >= 90 ? 'Excellent ride' : s >= 80 ? 'Safe ride' : s >= 60 ? 'Could be safer' : 'Risky ride';
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.text});
  final Color color;
  final String text;
  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 14, height: 4, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
      const SizedBox(width: 6),
      Text(text, style: const TextStyle(fontSize: 12, color: C.muted)),
    ]);
  }
}

class _Penalty extends StatelessWidget {
  const _Penalty({required this.icon, required this.label, required this.count, required this.each});
  final IconData icon;
  final String label;
  final int count;
  final int each;
  @override
  Widget build(BuildContext context) {
    final lost = count * each;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        IconBubble(icon, size: 34, color: lost > 0 ? C.red : C.muted, bg: lost > 0 ? C.redSoft : C.soft),
        const SizedBox(width: S.md),
        Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
        Text('$count×', style: const TextStyle(color: C.muted)),
        const SizedBox(width: S.md),
        SizedBox(
          width: 44,
          child: Text(lost > 0 ? '−$lost' : '0',
              textAlign: TextAlign.right,
              style: TextStyle(fontWeight: FontWeight.w800, color: lost > 0 ? C.red : C.faint)),
        ),
      ]),
    );
  }
}
