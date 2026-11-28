double _d(dynamic v, [double fallback = 0]) => v == null ? fallback : (v as num).toDouble();
double? _dn(dynamic v) => v == null ? null : (v as num).toDouble();
int _i(dynamic v, [int fallback = 0]) => v == null ? fallback : (v as num).toInt();
DateTime? _dt(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

class AppUser {
  AppUser({required this.id, required this.email, required this.displayName});
  final int id;
  final String email;
  final String displayName;
  factory AppUser.fromJson(Map<String, dynamic> j) =>
      AppUser(id: _i(j['id']), email: j['email'] ?? '', displayName: j['displayName'] ?? '');
}

class Device {
  Device.fromJson(Map<String, dynamic> j)
      : id = _i(j['id']),
        name = j['name'] ?? 'My vehicle',
        deviceKey = j['deviceKey'],
        riderName = j['riderName'],
        riderPhone = j['riderPhone'],
        speedLimitKmh = _i(j['speedLimitKmh'], 60),
        impactThreshold = _d(j['impactThreshold'], 2.5),
        tiltThresholdDeg = _i(j['tiltThresholdDeg'], 60),
        parkedMode = j['parkedMode'] == true,
        lcdMessage = j['lcdMessage'],
        lastSeenAt = _dt(j['lastSeenAt']),
        lastLat = _dn(j['lastLat']),
        lastLng = _dn(j['lastLng']),
        lastSpeedKmh = _d(j['lastSpeedKmh']),
        lastPitch = _d(j['lastPitch']),
        lastRoll = _d(j['lastRoll']),
        gpsFix = j['gpsFix'] == true,
        satellites = _i(j['satellites']),
        demoUntil = _dt(j['demoUntil']),
        escalationEnabled = j['escalationEnabled'] == true,
        escalationMinutes = _i(j['escalationMinutes'], 5),
        guardianTelegram = j['guardianTelegramChatId'] != null;

  final int id;
  final String name;
  final String? deviceKey;
  final String? riderName;
  final String? riderPhone;
  final int speedLimitKmh;
  final double impactThreshold;
  final int tiltThresholdDeg;
  final bool parkedMode;
  final String? lcdMessage;
  final DateTime? lastSeenAt;
  final double? lastLat;
  final double? lastLng;
  final double lastSpeedKmh;
  final double lastPitch;
  final double lastRoll;
  final bool gpsFix;
  final int satellites;
  final DateTime? demoUntil;
  final bool escalationEnabled;
  final int escalationMinutes;

  /// The guardian's Telegram is connected (ride + crash alerts on the phone).
  final bool guardianTelegram;

  String get rider => (riderName != null && riderName!.trim().isNotEmpty) ? riderName!.trim() : name;
  String get riderFirstName => rider.split(' ').first;
  bool get online => lastSeenAt != null && DateTime.now().difference(lastSeenAt!).inSeconds < 20;
  bool get demoRunning => demoUntil != null && demoUntil!.isAfter(DateTime.now());
  bool get hasLocation => lastLat != null && lastLng != null;
}

class Trip {
  Trip.fromJson(Map<String, dynamic> j)
      : id = _i(j['id']),
        status = j['status'] ?? 'completed',
        startedAt = _dt(j['startedAt']) ?? DateTime.now(),
        endedAt = _dt(j['endedAt']),
        distanceKm = _d(j['distanceKm']),
        maxSpeedKmh = _d(j['maxSpeedKmh']),
        movingSeconds = _i(j['movingSeconds']),
        harshBrakes = _i(j['harshBrakes']),
        harshAccels = _i(j['harshAccels']),
        sharpTurns = _i(j['sharpTurns']),
        overspeedSeconds = _i(j['overspeedSeconds']),
        score = _i(j['score'], 100),
        isDemo = j['isDemo'] == true;

  final int id;
  final String status;
  final DateTime startedAt;
  final DateTime? endedAt;
  final double distanceKm;
  final double maxSpeedKmh;
  final int movingSeconds;
  final int harshBrakes;
  final int harshAccels;
  final int sharpTurns;
  final int overspeedSeconds;
  final int score;
  final bool isDemo;
  bool get active => status == 'active';
}

class AlertItem {
  AlertItem.fromJson(Map<String, dynamic> j)
      : id = _i(j['id']),
        kind = j['kind'] ?? 'crash',
        severity = j['severity'] ?? 'minor',
        status = j['status'] ?? 'confirmed',
        impactG = _dn(j['impactG']),
        lat = _dn(j['lat']),
        lng = _dn(j['lng']),
        cancelDeadline = _dt(j['cancelDeadline']),
        createdAt = _dt(j['createdAt']) ?? DateTime.now(),
        isDemo = j['isDemo'] == true,
        whatsappSent = _i(j['contactsWhatsappSent']),
        whatsappFailed = _i(j['contactsWhatsappFailed']),
        escalatedAt = _dt(j['escalatedAt']);

  final int id;
  final String kind; // crash | fall | overspeed | motion
  final String severity; // minor | major
  final String status; // pending | confirmed | cancelled | acknowledged
  final double? impactG;
  final double? lat;
  final double? lng;
  final DateTime? cancelDeadline;
  final DateTime createdAt;
  final bool isDemo;
  final int whatsappSent;
  final int whatsappFailed;
  final DateTime? escalatedAt;

  bool get isAccident => kind == 'crash' || kind == 'fall';
  bool get isOpen => status == 'pending' || status == 'confirmed';
  bool get hasLocation => lat != null && lng != null;

  String get title => switch (kind) {
        'crash' => 'Crash detected',
        'fall' => 'Vehicle fall detected',
        'motion' => 'Parked vehicle moved',
        _ => 'Overspeeding',
      };
}

class Dashboard {
  Dashboard.fromJson(Map<String, dynamic> j)
      : device = Device.fromJson(j['device']),
        activeTrip = j['activeTrip'] == null ? null : Trip.fromJson(j['activeTrip']),
        openAlert = j['openAlert'] == null ? null : AlertItem.fromJson(j['openAlert']),
        // Phone clocks drift; the countdown uses the server's clock.
        clockOffset = _dt(j['serverTime'])?.difference(DateTime.now()) ?? Duration.zero;
  final Device device;
  final Trip? activeTrip;
  final AlertItem? openAlert;
  final Duration clockOffset;
}

class TripsData {
  TripsData.fromJson(Map<String, dynamic> j)
      : trips = (j['trips'] as List).map((t) => Trip.fromJson(t)).toList(),
        tripCount = _i(j['summary']?['tripCount']),
        totalKm = _d(j['summary']?['totalKm']),
        avgScore = _dn(j['summary']?['avgScore']),
        totalMovingSeconds = _i(j['summary']?['totalMovingSeconds']);
  final List<Trip> trips;
  final int tripCount;
  final double totalKm;
  final double? avgScore;
  final int totalMovingSeconds;
}

class TripPoint {
  TripPoint.fromJson(Map<String, dynamic> j)
      : lat = _d(j['lat']),
        lng = _d(j['lng']),
        speedKmh = _d(j['speedKmh']);
  final double lat;
  final double lng;
  final double speedKmh;
}

class TripDetail {
  TripDetail.fromJson(Map<String, dynamic> j)
      : trip = Trip.fromJson(j['trip']),
        points = (j['points'] as List).map((p) => TripPoint.fromJson(p)).toList();
  final Trip trip;
  final List<TripPoint> points;
}

class Contact {
  Contact.fromJson(Map<String, dynamic> j)
      : id = _i(j['id']),
        name = j['name'] ?? '',
        phone = j['phone'] ?? '',
        relation = j['relation'],
        whatsappLinked = j['whatsappVerifiedAt'] != null,
        telegramLinked = j['telegramChatId'] != null;
  final int id;
  final String name;
  final String phone;
  final String? relation;
  final bool whatsappLinked;
  final bool telegramLinked;
}

/// Same rule as the backend: start at 100, take points off per risky event.
class ScoreRules {
  static const harshBrake = 5;
  static const harshAccel = 3;
  static const sharpTurn = 4;
  static const overspeedMinute = 2;
}

class ContactsData {
  ContactsData.fromJson(Map<String, dynamic> j)
      : contacts = (j['contacts'] as List).map((c) => Contact.fromJson(c)).toList(),
        whatsappReady = j['whatsappReady'] == true,
        telegramReady = j['telegramReady'] == true;
  final List<Contact> contacts;

  /// true when the server WhatsApps every contact automatically (Whapi connected).
  final bool whatsappReady;

  /// true when Telegram alerts are set up on the server.
  final bool telegramReady;

  bool reaches(Contact c) => whatsappReady || (telegramReady && c.telegramLinked);
}
