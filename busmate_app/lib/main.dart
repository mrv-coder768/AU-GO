import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ==================================================
// CONFIGURATION
// ==================================================

const String supabaseUrl = 'https://kqieevynsnrjwtmbrjun.supabase.co';

const String supabasePublishableKey =
    'sb_publishable_B6zwL2jDYT6dXM-Rhy2Dtg_fzZaovzD';

final supabase = Supabase.instance.client;

const Color navy = Color(0xFF183653);
const Color green = Color(0xFF27845A);
const Color orange = Color(0xFF9A4D3A);
const Color muted = Color(0xFF667085);

// ==================================================
// MAIN
// ==================================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp();

  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );

  final messaging = FirebaseMessaging.instance;

  await messaging.requestPermission(alert: true, badge: true, sound: true);

  try {
    final token = await messaging.getToken();
    debugPrint('AU GO FCM TOKEN: $token');
  } catch (e) {
    debugPrint('FCM TOKEN ERROR: $e');
  }

  messaging.onTokenRefresh.listen((token) {
    debugPrint('AU GO FCM TOKEN REFRESHED: $token');
  });

  FirebaseMessaging.onMessage.listen((message) {
    debugPrint('AU GO NOTIFICATION RECEIVED');
    debugPrint('Title: ${message.notification?.title}');
    debugPrint('Body: ${message.notification?.body}');
  });

  runApp(const BusMateApp());
}

// ==================================================
// HELPERS
// ==================================================

double? toDouble(dynamic value) {
  if (value == null) return null;
  return double.tryParse(value.toString());
}

String formatIST(dynamic timestamp) {
  if (timestamp == null) return 'Not available';

  try {
    final date = DateTime.parse(
      timestamp.toString(),
    ).toUtc().add(const Duration(hours: 5, minutes: 30));

    String two(int value) => value.toString().padLeft(2, '0');

    return '${two(date.day)}-${two(date.month)}-${date.year} '
        '${two(date.hour)}:${two(date.minute)}:${two(date.second)}';
  } catch (_) {
    return 'Not available';
  }
}

int? calculateEtaMinutes(
  double? distanceKm,
  double? speedKmh, {
  double fallbackSpeedKmh = 20,
}) {
  if (distanceKm == null || !distanceKm.isFinite || distanceKm < 0) {
    return null;
  }

  if (speedKmh != null && (!speedKmh.isFinite || speedKmh < 0)) {
    return null;
  }

  if (speedKmh != null && speedKmh <= 3) {
    return null;
  }

  if (distanceKm <= 0.05) return 0;

  final speed = speedKmh != null && speedKmh >= 5 && speedKmh <= 60
      ? speedKmh
      : fallbackSpeedKmh;

  if (!speed.isFinite || speed <= 0) return null;

  final minutes = (distanceKm / speed) * 60;
  if (!minutes.isFinite) return null;

  return max(1, minutes.ceil());
}

double calculateDistanceKm(LatLng start, LatLng end) {
  const earthRadiusKm = 6371.0;

  final lat1 = start.latitude * pi / 180;
  final lat2 = end.latitude * pi / 180;

  final deltaLat = (end.latitude - start.latitude) * pi / 180;
  final deltaLng = (end.longitude - start.longitude) * pi / 180;

  final a =
      pow(sin(deltaLat / 2), 2) +
      cos(lat1) * cos(lat2) * pow(sin(deltaLng / 2), 2);

  return earthRadiusKm * 2 * atan2(sqrt(a), sqrt(1 - a));
}

double distancePointToGpsSegmentMeters(LatLng point, LatLng start, LatLng end) {
  final meanLatitude =
      (start.latitude + end.latitude + point.latitude) / 3 * pi / 180;

  final metersPerLongitudeDegree = 111320.0 * cos(meanLatitude);
  const metersPerLatitudeDegree = 110540.0;

  double x(double longitude) => longitude * metersPerLongitudeDegree;
  double y(double latitude) => latitude * metersPerLatitudeDegree;

  final px = x(point.longitude);
  final py = y(point.latitude);

  final ax = x(start.longitude);
  final ay = y(start.latitude);

  final bx = x(end.longitude);
  final by = y(end.latitude);

  final dx = bx - ax;
  final dy = by - ay;

  final lengthSquared = dx * dx + dy * dy;

  if (lengthSquared == 0) {
    return sqrt(pow(px - ax, 2) + pow(py - ay, 2));
  }

  final projection = ((px - ax) * dx + (py - ay) * dy) / lengthSquared;

  final t = projection.clamp(0.0, 1.0);

  final closestX = ax + t * dx;
  final closestY = ay + t * dy;

  return sqrt(pow(px - closestX, 2) + pow(py - closestY, 2));
}

LatLng? stopPosition(Map<String, dynamic> stop) {
  final lat = toDouble(stop['latitude']);
  final lng = toDouble(stop['longitude']);

  if (lat == null || lng == null) return null;

  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) {
    return null;
  }

  return LatLng(lat, lng);
}

// ==================================================
// APP
// ==================================================

class BusMateApp extends StatelessWidget {
  const BusMateApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AU GO',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF6F7F9),
        colorScheme: ColorScheme.fromSeed(
          seedColor: navy,
          primary: navy,
          secondary: orange,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: navy,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      home: const AUSplashScreen(),
    );
  }
}

// ==================================================
// SPLASH SCREEN
// ==================================================

class AUSplashScreen extends StatefulWidget {
  const AUSplashScreen({super.key});

  @override
  State<AUSplashScreen> createState() => _AUSplashScreenState();
}

class _AUSplashScreenState extends State<AUSplashScreen> {
  Timer? _splashTimer;

  @override
  void dispose() {
    _splashTimer?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();

    _splashTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const StudentHomePage()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              'assets/au_go_logo.png',
              width: 190,
              height: 190,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: 20),
            const Text(
              'AU GO',
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.bold,
                color: navy,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'ANURAG UNIVERSITY',
              style: TextStyle(fontSize: 12, letterSpacing: 2, color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================================================
// STUDENT HOME PAGE
// ==================================================

class StudentHomePage extends StatefulWidget {
  const StudentHomePage({super.key});

  @override
  State<StudentHomePage> createState() => _StudentHomePageState();
}

class _StudentHomePageState extends State<StudentHomePage> {
  static const String savedBusKey = 'au_go_selected_bus';
  static const String savedStopKey = 'au_go_selected_stop';

  List<String> buses = [];
  List<Map<String, dynamic>> stops = [];

  String? selectedBus;
  String? selectedStop;
  String? routeError;

  bool loadingBuses = true;
  bool loadingStops = false;
  bool registeringDevice = false;

  @override
  void initState() {
    super.initState();
    loadBuses();
  }

  Future<void> loadBuses() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final savedBus = prefs.getString(savedBusKey);
      final savedStop = prefs.getString(savedStopKey);

      final response = await supabase
          .from('buses')
          .select('bus_id')
          .eq('is_active', true);

      final result = response
          .map<String>((row) => row['bus_id'].toString())
          .toList();

      result.sort((a, b) => int.parse(a).compareTo(int.parse(b)));

      if (!mounted) return;

      final restoreBus = savedBus != null && result.contains(savedBus)
          ? savedBus
          : null;

      setState(() {
        buses = result;
        selectedBus = restoreBus;
        loadingBuses = false;
      });

      if (restoreBus != null) {
        await onBusSelected(restoreBus, restoreStopId: savedStop);
      } else {
        await prefs.remove(savedBusKey);
        await prefs.remove(savedStopKey);
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loadingBuses = false;
        routeError = 'Unable to load buses: $e';
      });
    }
  }

  Future<void> onBusSelected(String? busId, {String? restoreStopId}) async {
    if (busId == null) return;

    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(savedBusKey, busId);

    if (restoreStopId == null) {
      await prefs.remove(savedStopKey);
    }

    setState(() {
      selectedBus = busId;
      selectedStop = null;
      stops = [];
      routeError = null;
      loadingStops = true;
    });

    try {
      final route = await supabase
          .from('routes')
          .select('id')
          .eq('route_number', busId)
          .eq('is_active', true)
          .maybeSingle();

      if (route == null) {
        throw Exception('No active route found for Bus $busId.');
      }

      final stopResponse = await supabase
          .from('stops')
          .select(
            'id, stop_name, stop_order, latitude, longitude, scheduled_time',
          )
          .eq('route_id', route['id'])
          .eq('is_active', true)
          .order('stop_order');

      if (!mounted) return;

      final loadedStops = List<Map<String, dynamic>>.from(stopResponse);

      final restoredStop =
          restoreStopId != null &&
              loadedStops.any((s) => s['id'].toString() == restoreStopId)
          ? restoreStopId
          : null;

      setState(() {
        stops = loadedStops;
        selectedStop = restoredStop;
        loadingStops = false;

        if (stops.isEmpty) {
          routeError = 'No active stops found for Bus $busId.';
        }
      });

      if (restoredStop == null) {
        await prefs.remove(savedStopKey);
      } else {
        await prefs.setString(savedStopKey, restoredStop);
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loadingStops = false;
        routeError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<bool> registerStudentDevice({
    required String busId,
    required String stopId,
  }) async {
    try {
      final token = await FirebaseMessaging.instance.getToken();

      if (token == null || token.isEmpty) {
        throw Exception('Firebase device token is unavailable.');
      }

      final response = await supabase.functions.invoke(
        'register-student-device',
        body: {'device_token': token, 'bus_id': busId, 'stop_id': stopId},
      );

      debugPrint('AU GO REGISTRATION: ${response.data}');

      if (response.status != 200) {
        throw Exception('Registration failed. HTTP ${response.status}');
      }

      if (response.data is Map && response.data['success'] != true) {
        throw Exception(
          response.data['error']?.toString() ?? 'Device registration failed.',
        );
      }

      return true;
    } catch (e) {
      debugPrint('AU GO DEVICE REGISTRATION ERROR: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Notification registration failed: $e'),
            duration: const Duration(seconds: 5),
          ),
        );
      }

      return false;
    }
  }

  Future<void> trackMyBus() async {
    if (selectedBus == null || selectedStop == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select your bus and pickup stop.'),
        ),
      );
      return;
    }

    if (registeringDevice) return;

    setState(() => registeringDevice = true);

    await registerStudentDevice(busId: selectedBus!, stopId: selectedStop!);

    if (!mounted) return;

    setState(() => registeringDevice = false);

    final selected = stops.firstWhere(
      (s) => s['id'].toString() == selectedStop,
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BusTrackingPage(
          busId: selectedBus!,
          stopName: selected['stop_name'].toString(),
          stops: stops,
          selectedStopId: selectedStop!,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.play_circle_outline),
        label: const Text('TRY DEMO'),
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const BusTrackingPage(
                demoMode: true,
                busId: 'DEMO',
                stopName: 'Demo Pickup',
                selectedStopId: 'demo-2',
                stops: [
                  {
                    'id': 'demo-1',
                    'stop_name': 'Demo Start',
                    'latitude': 17.430,
                    'longitude': 78.650,
                  },
                  {
                    'id': 'demo-2',
                    'stop_name': 'Demo Pickup',
                    'latitude': 17.436,
                    'longitude': 78.655,
                  },
                  {
                    'id': 'demo-3',
                    'stop_name': 'Demo Destination',
                    'latitude': 17.442,
                    'longitude': 78.660,
                  },
                ],
              ),
            ),
          );
        },
      ),

      body: SafeArea(
        child: loadingBuses
            ? const Center(child: CircularProgressIndicator(color: navy))
            : buses.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(25),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.directions_bus_outlined,
                        size: 55,
                        color: muted,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Buses are unavailable right now',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: navy,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        routeError ?? 'Please try again.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 15),
                      OutlinedButton.icon(
                        onPressed: () {
                          setState(() => loadingBuses = true);
                          loadBuses();
                        },
                        icon: const Icon(Icons.refresh),
                        label: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: loadBuses,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Row(
                      children: [
                        Image.asset(
                          'assets/au_go_logo.png',
                          width: 48,
                          height: 48,
                        ),
                        const SizedBox(width: 10),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'AU GO',
                              style: TextStyle(
                                color: navy,
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'ANURAG UNIVERSITY',
                              style: TextStyle(
                                color: muted,
                                fontSize: 9,
                                letterSpacing: 1,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    const Text(
                      'Your campus ride,',
                      style: TextStyle(color: muted, fontSize: 15),
                    ),
                    const Text(
                      'made simpler.',
                      style: TextStyle(
                        color: navy,
                        fontSize: 29,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Choose your bus and pickup point to see its live location.',
                      style: TextStyle(color: muted),
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(19),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFE7EAF0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'PLAN YOUR JOURNEY',
                            style: TextStyle(
                              color: muted,
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                              letterSpacing: 1,
                            ),
                          ),
                          const SizedBox(height: 20),
                          const Text(
                            'Select your bus',
                            style: TextStyle(
                              color: navy,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: selectedBus,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              hintText: 'Choose bus number',
                              prefixIcon: Icon(
                                Icons.directions_bus,
                                color: navy,
                              ),
                            ),
                            items: buses.map((bus) {
                              return DropdownMenuItem(
                                value: bus,
                                child: Text('Bus $bus'),
                              );
                            }).toList(),
                            onChanged: loadingStops || registeringDevice
                                ? null
                                : onBusSelected,
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            'Choose your pickup stop',
                            style: TextStyle(
                              color: navy,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: selectedStop,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              hintText: 'Choose pickup point',
                              prefixIcon: Icon(
                                Icons.location_on_outlined,
                                color: navy,
                              ),
                            ),
                            items: stops.map((stop) {
                              return DropdownMenuItem(
                                value: stop['id'].toString(),
                                child: Text(
                                  stop['stop_name'].toString(),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged:
                                stops.isEmpty ||
                                    loadingStops ||
                                    registeringDevice
                                ? null
                                : (value) async {
                                    setState(() => selectedStop = value);

                                    final prefs =
                                        await SharedPreferences.getInstance();

                                    if (value == null) {
                                      await prefs.remove(savedStopKey);
                                    } else {
                                      await prefs.setString(
                                        savedStopKey,
                                        value,
                                      );
                                    }
                                  },
                          ),
                          if (loadingStops) ...[
                            const SizedBox(height: 12),
                            const LinearProgressIndicator(),
                            const SizedBox(height: 5),
                            const Text(
                              'Loading stops...',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                          ],
                          if (routeError != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              routeError!,
                              style: const TextStyle(
                                color: orange,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          const SizedBox(height: 22),
                          SizedBox(
                            width: double.infinity,
                            height: 54,
                            child: ElevatedButton(
                              onPressed: loadingStops || registeringDevice
                                  ? null
                                  : trackMyBus,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: navy,
                                foregroundColor: Colors.white,
                              ),
                              child: registeringDevice
                                  ? const CircularProgressIndicator(
                                      color: Colors.white,
                                    )
                                  : const Text(
                                      'TRACK MY BUS',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Get notified about your bus arrival and pickup stop.',
                      style: TextStyle(color: muted, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

// ==================================================
// BUS TRACKING PAGE
// ==================================================

class BusTrackingPage extends StatefulWidget {
  final bool demoMode;
  final String busId;
  final String stopName;
  final List<Map<String, dynamic>> stops;
  final String selectedStopId;

  const BusTrackingPage({
    this.demoMode = false,
    super.key,
    required this.busId,
    required this.stopName,
    required this.stops,
    required this.selectedStopId,
  });

  @override
  State<BusTrackingPage> createState() => _BusTrackingPageState();
}

class _BusTrackingPageState extends State<BusTrackingPage> {
  final MapController mapController = MapController();

  Timer? refreshTimer;

  LatLng? busPosition;
  LatLng? previousBusPosition;

  String? lastUpdated;
  String? locationError;

  double? busSpeedKmh;

  bool trackingActive = false;
  bool loadingLocation = true;
  bool requestInProgress = false;
  bool hasCenteredMap = false;

  DateTime? lastProcessedGpsAt;

  final Set<String> crossedStopIds = {};

  static const double stopCrossingRadiusMeters = 200;
  static const double stopCurrentPositionRadiusMeters = 150;

  static const double fallbackSpeedKmh = 20;

  static const Duration maxGpsAge = Duration(seconds: 60);

  // ETA ROUTING

  double? roadDistanceKm;
  List<LatLng> roadRoutePoints = [];

  String? roadRouteError;
  bool routeLoading = false;
  bool routeRequestInProgress = false;

  LatLng? lastRouteRequestPosition;
  DateTime? lastRouteRequestAt;
  String? lastRouteTargetStopId;

  // FULL ROUTE LINE

  List<LatLng> routeLinePoints = [];
  String? routeLineError;

  bool fullRouteRequestInProgress = false;
  LatLng? lastFullRouteRequestPosition;
  DateTime? lastFullRouteRequestAt;
  String? lastFullRouteSignature;

  static const LatLng defaultCenter = LatLng(17.43, 78.65);

  @override
  void initState() {
    super.initState();

    loadBusLocation();

    refreshTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => loadBusLocation(),
    );
  }

  // --------------------------------------------------
  // STOP GETTERS
  // --------------------------------------------------

  Map<String, dynamic>? get selectedStopData {
    for (final stop in widget.stops) {
      if (stop['id'].toString() == widget.selectedStopId) {
        return stop;
      }
    }
    return null;
  }

  LatLng? get selectedStopPosition {
    final stop = selectedStopData;
    if (stop == null) return null;
    return stopPosition(stop);
  }

  List<Map<String, dynamic>> get trackingStops => widget.stops;

  Map<String, dynamic>? get nextUpcomingStop {
    for (final stop in trackingStops) {
      if (!crossedStopIds.contains(stop['id'].toString())) {
        return stop;
      }
    }
    return null;
  }

  LatLng? get nextUpcomingStopPosition {
    final stop = nextUpcomingStop;
    if (stop == null) return null;
    return stopPosition(stop);
  }

  bool get isBusStopped {
    return busSpeedKmh != null && busSpeedKmh! <= 3;
  }

  double get estimatedSpeedKmh {
    if (busSpeedKmh != null && busSpeedKmh! >= 5 && busSpeedKmh! <= 60) {
      return busSpeedKmh!;
    }
    return fallbackSpeedKmh;
  }

  int? get estimatedArrivalMinutes {
    return calculateEtaMinutes(
      roadDistanceKm,
      busSpeedKmh,
      fallbackSpeedKmh: fallbackSpeedKmh,
    );
  }

  // --------------------------------------------------
  // UPDATED STOP CROSSING DETECTION
  // --------------------------------------------------

  void updateStopProgress(LatLng currentPosition, DateTime recordedAt) {
    if (lastProcessedGpsAt != null &&
        !recordedAt.isAfter(lastProcessedGpsAt!)) {
      return;
    }

    final previousPosition = previousBusPosition;
    final routeStops = trackingStops;

    if (routeStops.isEmpty) return;

    final movementMeters = previousPosition == null
        ? 0.0
        : calculateDistanceKm(previousPosition, currentPosition) * 1000;

    debugPrint('========== AU GO STOP DEBUG ==========');
    debugPrint('Selected pickup ID: ${widget.selectedStopId}');
    debugPrint('GPS: $currentPosition');
    debugPrint('Movement: ${movementMeters.toStringAsFixed(1)}m');

    bool progressChanged = false;

    // Always check the selected pickup, including the first GPS update.
    final pickup = selectedStopData;

    if (pickup == null) {
      debugPrint('ERROR: Selected pickup not found!');
    } else {
      final pickupId = pickup['id'].toString();
      final pickupPosition = stopPosition(pickup);

      debugPrint('Pickup: ${pickup['stop_name']}');
      debugPrint('Pickup ID: $pickupId');
      debugPrint('Pickup coordinates: $pickupPosition');

      if (pickupPosition == null) {
        debugPrint('ERROR: Pickup coordinates are invalid!');
      } else if (!crossedStopIds.contains(pickupId)) {
        final currentDistance =
            calculateDistanceKm(currentPosition, pickupPosition) * 1000;

        final segmentDistance = previousPosition == null
            ? double.infinity
            : distancePointToGpsSegmentMeters(
                pickupPosition,
                previousPosition,
                currentPosition,
              );

        debugPrint(
          'YOUR PICKUP DISTANCE: ${currentDistance.toStringAsFixed(1)}m',
        );

        debugPrint('GPS PATH DISTANCE: ${segmentDistance.toStringAsFixed(1)}m');

        // Current position check works even if the bus is stationary.
        // GPS path check catches the bus passing between GPS updates.
        if (currentDistance <= stopCurrentPositionRadiusMeters ||
            segmentDistance <= stopCrossingRadiusMeters) {
          crossedStopIds.add(pickupId);
          progressChanged = true;

          debugPrint('======================================');
          debugPrint('AU GO PICKUP CROSSED!');
          debugPrint('GREEN TICK: ${pickup['stop_name']}');
          debugPrint('======================================');
        }
      } else {
        debugPrint('Pickup was already crossed.');
      }
    }

    // Check all remaining route stops independently.
    for (final stop in routeStops) {
      final stopId = stop['id'].toString();

      if (crossedStopIds.contains(stopId)) continue;

      final position = stopPosition(stop);

      if (position == null) {
        debugPrint('Invalid coordinates: ${stop['stop_name']}');
        continue;
      }

      final currentDistance =
          calculateDistanceKm(currentPosition, position) * 1000;

      final segmentDistance = previousPosition == null
          ? double.infinity
          : distancePointToGpsSegmentMeters(
              position,
              previousPosition,
              currentPosition,
            );

      if (currentDistance <= stopCurrentPositionRadiusMeters ||
          segmentDistance <= stopCrossingRadiusMeters) {
        crossedStopIds.add(stopId);
        progressChanged = true;

        debugPrint('AU GO STOP CROSSED: ${stop['stop_name']}');
      }
    }

    // Save the current GPS position AFTER checking the previous-to-current path.
    previousBusPosition = currentPosition;
    lastProcessedGpsAt = recordedAt;

    if (mounted && progressChanged) {
      setState(() {});
    }

    debugPrint('Crossed IDs: $crossedStopIds');
    debugPrint('======================================');
  }
  // --------------------------------------------------
  // RESET ETA WHEN NEXT STOP CHANGES
  // --------------------------------------------------

  void resetEtaForNewStop(String? targetId) {
    if (targetId == lastRouteTargetStopId) return;

    lastRouteTargetStopId = targetId;

    lastRouteRequestPosition = null;
    lastRouteRequestAt = null;

    roadDistanceKm = null;
    roadRoutePoints = [];
    roadRouteError = null;
    routeLoading = true;
  }

  // --------------------------------------------------
  // LOAD ROAD ETA TO NEXT UPCOMING STOP
  // --------------------------------------------------

  Future<void> loadRoadRoute(LatLng currentBusPosition) async {
    final targetStop = nextUpcomingStop;
    final targetPosition = nextUpcomingStopPosition;

    if (targetStop == null) {
      if (!mounted) return;

      setState(() {
        roadDistanceKm = 0;
        roadRoutePoints = [];
        roadRouteError = null;
        routeLoading = false;
      });

      return;
    }

    final targetId = targetStop['id'].toString();

    if (targetPosition == null) {
      if (!mounted) return;

      setState(() {
        roadRouteError = 'Next stop coordinates are unavailable.';
        routeLoading = false;
      });

      return;
    }

    resetEtaForNewStop(targetId);

    final now = DateTime.now();

    final movedEnough =
        lastRouteRequestPosition == null ||
        calculateDistanceKm(lastRouteRequestPosition!, currentBusPosition) >=
            0.15;

    final needsRefresh =
        lastRouteRequestAt == null ||
        now.difference(lastRouteRequestAt!) >= const Duration(seconds: 45);

    if (!movedEnough && !needsRefresh) return;
    if (routeRequestInProgress) return;

    routeRequestInProgress = true;

    lastRouteRequestPosition = currentBusPosition;
    lastRouteRequestAt = now;

    if (mounted) {
      setState(() {
        routeLoading = true;
        roadRouteError = null;
      });
    }

    try {
      final coordinates =
          '${currentBusPosition.longitude},${currentBusPosition.latitude};'
          '${targetPosition.longitude},${targetPosition.latitude}';

      final uri = Uri.https(
        'router.project-osrm.org',
        '/route/v1/driving/$coordinates',
        {'overview': 'full', 'geometries': 'geojson', 'steps': 'false'},
      );

      final response = await http.get(uri).timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        throw Exception(
          'Routing service returned HTTP ${response.statusCode}.',
        );
      }

      final data = jsonDecode(response.body);

      if (data['code'] != 'Ok') {
        throw Exception(
          data['message']?.toString() ?? 'No driving route found.',
        );
      }

      final routes = data['routes'] as List?;

      if (routes == null || routes.isEmpty) {
        throw Exception('No driving route found.');
      }

      final route = routes.first;
      final distanceMeters = toDouble(route['distance']);

      if (distanceMeters == null) {
        throw Exception('Road distance was not returned.');
      }

      final coordinatesList = route['geometry']['coordinates'] as List?;

      if (coordinatesList == null || coordinatesList.isEmpty) {
        throw Exception('Route geometry is unavailable.');
      }

      final points = <LatLng>[];

      for (final coordinate in coordinatesList) {
        if (coordinate is! List || coordinate.length < 2) continue;

        final lng = toDouble(coordinate[0]);
        final lat = toDouble(coordinate[1]);

        if (lat != null && lng != null) {
          points.add(LatLng(lat, lng));
        }
      }

      if (!mounted) return;

      if (nextUpcomingStop?['id'].toString() != targetId) return;

      setState(() {
        roadDistanceKm = distanceMeters / 1000;
        roadRoutePoints = points;
        roadRouteError = null;
        routeLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      if (nextUpcomingStop?['id'].toString() == targetId) {
        setState(() {
          roadRouteError = e.toString().replaceFirst('Exception: ', '');
          routeLoading = false;
        });
      }
    } finally {
      routeRequestInProgress = false;
    }
  }

  // --------------------------------------------------
  // FULL REMAINING ROAD ROUTE
  // --------------------------------------------------

  Future<void> loadFullRouteLine(LatLng currentBusPosition) async {
    final upcomingStops = trackingStops
        .where((stop) => !crossedStopIds.contains(stop['id'].toString()))
        .toList();

    if (upcomingStops.isEmpty) {
      if (!mounted) return;

      setState(() {
        routeLinePoints = [];
        routeLineError = null;
      });

      lastFullRouteSignature = '';
      return;
    }

    final signature = upcomingStops
        .map((stop) => stop['id'].toString())
        .join('|');

    final stopsChanged = signature != lastFullRouteSignature;

    if (stopsChanged && routeLinePoints.isNotEmpty && mounted) {
      setState(() {
        routeLinePoints = [];
        routeLineError = null;
      });
    }

    final stopPositions = <LatLng>[];

    for (final stop in upcomingStops) {
      final position = stopPosition(stop);

      if (position == null) {
        if (!mounted) return;

        setState(() {
          routeLinePoints = [];
          routeLineError = 'Some route stops do not have GPS coordinates.';
        });

        return;
      }

      stopPositions.add(position);
    }

    final now = DateTime.now();

    final movedEnough =
        lastFullRouteRequestPosition == null ||
        calculateDistanceKm(
              lastFullRouteRequestPosition!,
              currentBusPosition,
            ) >=
            0.15;

    final needsRefresh =
        lastFullRouteRequestAt == null ||
        now.difference(lastFullRouteRequestAt!) >= const Duration(seconds: 60);

    if (!movedEnough && !needsRefresh && !stopsChanged) return;
    if (fullRouteRequestInProgress) return;

    fullRouteRequestInProgress = true;

    lastFullRouteRequestPosition = currentBusPosition;
    lastFullRouteRequestAt = now;
    lastFullRouteSignature = signature;

    try {
      final waypoints = <LatLng>[currentBusPosition, ...stopPositions];

      final coordinates = waypoints
          .map((point) => '${point.longitude},${point.latitude}')
          .join(';');

      final uri = Uri.https(
        'router.project-osrm.org',
        '/route/v1/driving/$coordinates',
        {'overview': 'full', 'geometries': 'geojson', 'steps': 'false'},
      );

      final response = await http.get(uri).timeout(const Duration(seconds: 25));

      if (response.statusCode != 200) {
        throw Exception(
          'Routing service returned HTTP ${response.statusCode}.',
        );
      }

      final data = jsonDecode(response.body);

      if (data['code'] != 'Ok') {
        throw Exception('No route found.');
      }

      final routes = data['routes'] as List?;

      if (routes == null || routes.isEmpty) {
        throw Exception('No road route found.');
      }

      final coordinatesList = routes.first['geometry']['coordinates'] as List?;

      if (coordinatesList == null) {
        throw Exception('Route geometry unavailable.');
      }

      final points = <LatLng>[];

      for (final coordinate in coordinatesList) {
        if (coordinate is! List || coordinate.length < 2) continue;

        final lng = toDouble(coordinate[0]);
        final lat = toDouble(coordinate[1]);

        if (lat != null && lng != null) {
          points.add(LatLng(lat, lng));
        }
      }

      if (!mounted) return;

      final currentSignature = trackingStops
          .where((stop) => !crossedStopIds.contains(stop['id'].toString()))
          .map((stop) => stop['id'].toString())
          .join('|');

      if (currentSignature != signature) return;

      setState(() {
        routeLinePoints = points;
        routeLineError = null;
      });
    } catch (e) {
      if (!mounted) return;

      final currentSignature = trackingStops
          .where((stop) => !crossedStopIds.contains(stop['id'].toString()))
          .map((stop) => stop['id'].toString())
          .join('|');

      if (currentSignature == signature) {
        setState(() {
          routeLineError = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      fullRouteRequestInProgress = false;
    }
  }

  // --------------------------------------------------
  // LOCATION ERROR
  // --------------------------------------------------

  void clearBusLocation(String message) {
    if (!mounted) return;

    setState(() {
      busPosition = null;
      busSpeedKmh = null;
      trackingActive = false;
      loadingLocation = false;
      locationError = message;

      roadDistanceKm = null;
      roadRoutePoints = [];
      routeLoading = false;

      routeLinePoints = [];
    });
  }

  // --------------------------------------------------
  // LOAD BUS GPS FROM SUPABASE
  // --------------------------------------------------

  int demoTick = 0;

  Future<void> loadDemoLocation() async {
    if (!mounted) return;

    final points = widget.stops.map(stopPosition).whereType<LatLng>().toList();

    if (points.length < 2) return;

    const stepsPerSegment = 12;
    final totalSteps = (points.length - 1) * stepsPerSegment;

    if (demoTick > totalSteps) {
      demoTick = 0;
      crossedStopIds.clear();
      previousBusPosition = null;
      lastProcessedGpsAt = null;
    }

    final segment = min(demoTick ~/ stepsPerSegment, points.length - 2);

    final fraction = (demoTick - segment * stepsPerSegment) / stepsPerSegment;

    final start = points[segment];
    final end = points[segment + 1];

    final position = LatLng(
      start.latitude + (end.latitude - start.latitude) * fraction,
      start.longitude + (end.longitude - start.longitude) * fraction,
    );

    final now = DateTime.now();

    updateStopProgress(position, now);

    final target = nextUpcomingStopPosition;

    setState(() {
      busPosition = position;
      busSpeedKmh = 30;
      trackingActive = true;
      loadingLocation = false;
      locationError = null;
      lastUpdated = now.toIso8601String();
      routeLinePoints = points;
      roadDistanceKm = target == null
          ? null
          : calculateDistanceKm(position, target);
      roadRoutePoints = target == null
          ? <LatLng>[]
          : <LatLng>[position, target];
    });

    demoTick++;
  }

  Future<void> loadBusLocation() async {
    if (widget.demoMode) {
      await loadDemoLocation();
      return;
    }
    if (requestInProgress) return;

    requestInProgress = true;

    try {
      final response = await supabase
          .from('driver_live_locations')
          .select(
            'bus_id, latitude, longitude, speed, recorded_at, tracking_active',
          )
          .eq('bus_id', widget.busId)
          .order('recorded_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (!mounted) return;

      if (response == null) {
        clearBusLocation('No GPS location received for Bus ${widget.busId}.');
        return;
      }

      if (response['tracking_active'] != true) {
        clearBusLocation('Bus ${widget.busId} is not currently tracking.');
        return;
      }

      final timestamp = response['recorded_at']?.toString();

      final recordedAt = timestamp == null
          ? null
          : DateTime.tryParse(timestamp);

      if (recordedAt == null) {
        clearBusLocation('Bus GPS timestamp is unavailable.');
        return;
      }

      final gpsAge = DateTime.now().toUtc().difference(recordedAt.toUtc());

      if (gpsAge > maxGpsAge || gpsAge < const Duration(seconds: -30)) {
        clearBusLocation('Bus location is outdated. Waiting for fresh GPS.');
        return;
      }

      final latitude = toDouble(response['latitude']);
      final longitude = toDouble(response['longitude']);
      final speedMps = toDouble(response['speed']);

      if (latitude == null ||
          longitude == null ||
          latitude < -90 ||
          latitude > 90 ||
          longitude < -180 ||
          longitude > 180) {
        clearBusLocation('Invalid bus GPS coordinates.');
        return;
      }

      final newPosition = LatLng(latitude, longitude);

      updateStopProgress(newPosition, recordedAt);

      if (!mounted) return;

      setState(() {
        busPosition = newPosition;
        busSpeedKmh = speedMps == null ? null : speedMps * 3.6;
        lastUpdated = recordedAt.toIso8601String();
        trackingActive = true;
        loadingLocation = false;
        locationError = null;
      });

      if (!hasCenteredMap) {
        hasCenteredMap = true;
        mapController.move(newPosition, 15);
      }

      unawaited(loadRoadRoute(newPosition));
      unawaited(loadFullRouteLine(newPosition));
    } catch (e) {
      if (!mounted) return;
      clearBusLocation('Unable to get bus location: $e');
    } finally {
      requestInProgress = false;
    }
  }

  // --------------------------------------------------
  // MAP STOP MARKERS
  // --------------------------------------------------

  List<Marker> buildStopMarkers() {
    final markers = <Marker>[];

    for (final stop in widget.stops) {
      final position = stopPosition(stop);
      if (position == null) continue;

      final stopId = stop['id'].toString();

      final isSelected = stopId == widget.selectedStopId;
      final isCrossed = crossedStopIds.contains(stopId);
      final isNext = nextUpcomingStop?['id'].toString() == stopId;

      Color markerColor;

      if (isCrossed) {
        markerColor = green;
      } else if (isNext) {
        markerColor = const Color(0xFF1683D8);
      } else if (isSelected) {
        markerColor = orange;
      } else {
        markerColor = navy;
      }

      String label;

      if (isCrossed && isSelected) {
        label = 'YOUR PICKUP Ã¢Å“â€œ';
      } else if (isCrossed) {
        label = '${stop['stop_name']} Ã¢Å“â€œ';
      } else if (isNext && isSelected) {
        label = 'YOUR PICKUP Ã¢â‚¬Â¢ NEXT';
      } else if (isNext) {
        label = '${stop['stop_name']} Ã¢â‚¬Â¢ NEXT';
      } else if (isSelected) {
        label = 'YOUR PICKUP';
      } else {
        label = stop['stop_name'].toString();
      }

      markers.add(
        Marker(
          point: position,
          width: 140,
          height: 72,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isCrossed
                    ? Icons.check_circle
                    : isNext
                    ? Icons.location_on
                    : Icons.location_on_outlined,
                size: isCrossed ? 32 : (isNext ? 34 : 29),
                color: markerColor,
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                decoration: BoxDecoration(
                  color: isCrossed ? green : Colors.white,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: markerColor),
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9,
                    color: isCrossed ? Colors.white : markerColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return markers;
  }

  // --------------------------------------------------
  // NEXT STOP / ETA CARD
  // --------------------------------------------------

  Widget buildNextStopCard() {
    final nextStop = nextUpcomingStop;
    final nextName = nextStop?['stop_name']?.toString();

    String headline;
    String supporting;

    if (busPosition == null) {
      headline = 'Waiting for bus GPS';
      supporting = 'The next stop will appear when live GPS is available.';
    } else if (nextStop == null) {
      headline = 'Route completed';
      supporting = 'The bus has crossed all route stops.';
    } else if (nextUpcomingStopPosition == null) {
      headline = 'Coordinates unavailable';
      supporting = 'GPS coordinates are missing for $nextName.';
    } else if (isBusStopped) {
      headline = 'Bus is currently stopped';
      supporting = 'Next stop: $nextName. ETA will update when the bus moves.';
    } else if (routeLoading && roadDistanceKm == null) {
      headline = 'Calculating ETA';
      supporting = 'Finding the road distance to $nextName.';
    } else if (roadDistanceKm == null || estimatedArrivalMinutes == null) {
      headline = 'Waiting for route';
      supporting = 'Calculating distance to $nextName.';
    } else if (estimatedArrivalMinutes == 0) {
      headline = 'Arriving now';
      supporting = '$nextName is very close.';
    } else {
      headline = '$estimatedArrivalMinutes min';
      supporting =
          'Estimated time to reach $nextName - '
          '${roadDistanceKm!.toStringAsFixed(1)} km by road';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE7EAF0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.near_me_rounded, color: green, size: 20),
              SizedBox(width: 8),
              Text(
                'NEXT UPCOMING STOP',
                style: TextStyle(
                  color: muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            nextName ?? 'All stops completed',
            style: const TextStyle(
              color: navy,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            headline,
            style: const TextStyle(
              color: green,
              fontSize: 29,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            supporting,
            style: const TextStyle(color: muted, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 15),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.person_pin_circle_outlined,
                color: orange,
                size: 19,
              ),
              const SizedBox(width: 7),
              const Text(
                'Your pickup point',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  widget.stopName,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.speed_rounded, color: navy, size: 19),
              const SizedBox(width: 7),
              const Text(
                'Bus speed',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const Spacer(),
              Text(
                busSpeedKmh == null
                    ? 'Unavailable'
                    : '${busSpeedKmh!.toStringAsFixed(1)} km/h',
                style: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'ETA uses OpenStreetMap road distance and the latest available bus speed. Live traffic is not included.',
            style: TextStyle(color: muted, fontSize: 10, height: 1.4),
          ),
          if (routeLoading) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(color: navy, minHeight: 2),
          ],
          if (roadRouteError != null) ...[
            const SizedBox(height: 8),
            Text(
              roadRouteError!,
              style: const TextStyle(color: orange, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  // --------------------------------------------------
  // MAP LEGEND
  // --------------------------------------------------

  Widget buildMapLegend() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x18000000), blurRadius: 8)],
      ),
      child: const Wrap(
        spacing: 12,
        runSpacing: 7,
        children: [
          _LegendItem(color: green, icon: Icons.check_circle, label: 'Crossed'),
          _LegendItem(
            color: Color(0xFF1683D8),
            icon: Icons.location_on,
            label: 'Next',
          ),
          _LegendItem(
            color: orange,
            icon: Icons.person_pin_circle,
            label: 'Your pickup',
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------
  // DISPOSE
  // --------------------------------------------------

  @override
  void dispose() {
    refreshTimer?.cancel();
    super.dispose();
  }

  // --------------------------------------------------
  // TRACKING PAGE UI
  // --------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final center = busPosition ?? defaultCenter;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7F9),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.demoMode ? 'DEMO MODE - SIMULATED' : 'Bus ${widget.busId}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const Text(
              'AU GO Ã¢â‚¬Â¢ LIVE TRACKING',
              style: TextStyle(
                fontSize: 9,
                letterSpacing: 1,
                color: Color(0xFFD7E0E9),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh location',
            onPressed: loadBusLocation,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 6,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: mapController,
                  options: MapOptions(initialCenter: center, initialZoom: 13),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.busmate_app',
                    ),

                    if (routeLinePoints.length >= 2)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: routeLinePoints,
                            strokeWidth: 5,
                            color: navy,
                          ),
                        ],
                      ),

                    if (roadRoutePoints.length >= 2)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: roadRoutePoints,
                            strokeWidth: 4,
                            color: green,
                          ),
                        ],
                      ),

                    MarkerLayer(
                      markers: [
                        ...buildStopMarkers(),

                        if (busPosition != null)
                          Marker(
                            point: busPosition!,
                            width: 58,
                            height: 58,
                            child: Container(
                              decoration: BoxDecoration(
                                color: navy,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 3,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x33000000),
                                    blurRadius: 8,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.directions_bus,
                                color: Colors.white,
                                size: 27,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),

                // GPS STATUS
                Positioned(
                  left: 12,
                  top: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.circle,
                          size: 9,
                          color: trackingActive
                              ? green
                              : const Color(0xFFB7791F),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          trackingActive ? 'LIVE GPS' : 'WAITING FOR GPS',
                          style: const TextStyle(
                            color: navy,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // MAP LEGEND
                Positioned(left: 12, bottom: 12, child: buildMapLegend()),

                // RECENTER BUTTON
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: FloatingActionButton.small(
                    heroTag: 'recenterBusMap',
                    backgroundColor: Colors.white,
                    foregroundColor: navy,
                    onPressed: () {
                      final target = busPosition ?? selectedStopPosition;

                      if (target != null) {
                        mapController.move(target, 15);
                      }
                    },
                    child: const Icon(Icons.my_location),
                  ),
                ),
              ],
            ),
          ),

          // BOTTOM INFORMATION PANEL
          Expanded(
            flex: 6,
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Color(0xFFF6F7F9),
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(15, 14, 15, 20),
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD0D5DD),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 13),

                  buildNextStopCard(),

                  const SizedBox(height: 12),

                  // TRACKING STATUS
                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE7EAF0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'TRACKING STATUS',
                          style: TextStyle(
                            color: muted,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Icon(
                              Icons.circle,
                              size: 10,
                              color: trackingActive
                                  ? green
                                  : const Color(0xFFB7791F),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                trackingActive
                                    ? 'Live tracking is active'
                                    : 'Waiting for an active bus location',
                                style: const TextStyle(
                                  color: navy,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Last updated: ${formatIST(lastUpdated)}',
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                        if (locationError != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            locationError!,
                            style: const TextStyle(color: orange, fontSize: 11),
                          ),
                        ],
                        if (loadingLocation) ...[
                          const SizedBox(height: 10),
                          const LinearProgressIndicator(
                            color: navy,
                            minHeight: 2,
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  const Center(
                    child: Text(
                      'AU GO Ã¢â‚¬Â¢ Anurag University Transport',
                      style: TextStyle(color: Color(0xFF98A2B3), fontSize: 10),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ==================================================
// MAP LEGEND ITEM
// ==================================================

class _LegendItem extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String label;

  const _LegendItem({
    required this.color,
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 13),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF344054),
            fontSize: 9,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
