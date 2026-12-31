import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide toDouble;
import 'package:shared_preferences/shared_preferences.dart';

import 'tracking/geometry.dart';
import 'tracking/live_fix.dart';
import 'tracking/live_speed.dart';
import 'tracking/campus_path.dart';
import 'tracking/trip_snapshot.dart';
import 'tracking/tracking_labels.dart';
export 'tracking/geometry.dart';

// ==================================================
// CONFIGURATION
// ==================================================

const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');

String supabasePublishableKey = '';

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
  try {
    supabasePublishableKey = (await rootBundle.loadString('assets/bus18-client.txt')).trim();
  } catch (_) {
    supabasePublishableKey = '';
  }
  if (!supabasePublishableKey.startsWith('sb_publishable_')) {
    runApp(MaterialApp(home: Scaffold(body: SafeArea(child: Center(
      child: Padding(padding: const EdgeInsets.all(24), child: TextField(
        autocorrect: false,
        enableSuggestions: false,
        decoration: const InputDecoration(
          labelText: 'Bus 18 pilot setup',
          helperText: 'Enter only the project publishable key and tap Done.',
        ),
        onSubmitted: (value) {
          if (!value.trim().startsWith('sb_publishable_')) return;
          supabasePublishableKey = value.trim();
          unawaited(launchPilot());
        },
      )),
    )))));
    return;
  }
  await launchPilot();
}

Future<void> launchPilot() async {

  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );
  runApp(const BusMateApp());
}

// ==================================================
// HELPERS
// ==================================================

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

// ==================================================
// APP
// ==================================================

class BusMateApp extends StatelessWidget {
  const BusMateApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AU Go',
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
              'AU Go',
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
  bool get registeringDevice => false;
  bool refreshing = false;


  @override
  void initState() {
    super.initState();
    loadBuses();
  }

  Future<void> loadBuses() async {
    if (refreshing || registeringDevice || loadingStops) return;
    refreshing = true;
    if (mounted) setState(() => loadingBuses = true);
    try {
      final prefs = await SharedPreferences.getInstance();

      final savedBus = prefs.getString(savedBusKey);
      final savedStop = prefs.getString(savedStopKey);

      final response = await supabase
          .from('buses')
          .select('bus_id').eq('bus_id', '18')
          .eq('is_active', true).timeout(const Duration(seconds: 12));

      final result = response
          .map<String>((row) => row['bus_id'].toString())
          .toList();

      result.sort((a, b) {
        final left = int.tryParse(a);
        final right = int.tryParse(b);
        if (left == null && right == null) return a.compareTo(b);
        if (left == null) return 1;
        if (right == null) return -1;
        return left.compareTo(right);
      });

      if (!mounted) return;

      final restoreBus = savedBus != null && result.contains(savedBus)
          ? savedBus
          : (result.contains('18') ? '18' : null);

      setState(() {
        buses = result;
        selectedBus = restoreBus;
        selectedStop = null;
        stops = [];
        routeError = null;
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
        routeError = 'Check your connection and try again.';
      });
    } finally {
      refreshing = false;
    }
  }

  Future<void> onBusSelected(String? busId, {String? restoreStopId}) async {
    if (busId == null || loadingStops || registeringDevice) return;
    setState(() => loadingStops = true);

    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(savedBusKey, busId);

    if (restoreStopId == null) {
      await prefs.remove(savedStopKey);
    }

    if (!mounted) return;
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
          .maybeSingle().timeout(const Duration(seconds: 12));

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
          .order('stop_order').timeout(const Duration(seconds: 12));

      if (!mounted) return;

      final loadedStops = List<Map<String, dynamic>>.from(stopResponse);
      if (busId == '18') {
        int rank(Map<String, dynamic> stop) {
          final name = stop['stop_name'].toString().trim().toUpperCase();
          if (name.contains('LB NAGAR')) return 0;
          if (name == 'RR COURT') return 1;
          if (name == 'WHITE HOUSE') return 2;
          if (name.contains('ASTHALAKSHMI')) return 3;
          if (name.contains('UPPAL')) return 4;
          if (name == 'COLLEGE CAMPUS') return 5;
          return -1;
        }
        final ranks = loadedStops.map(rank).toSet();
        if (loadedStops.length != 6 || ranks.length != 6 || ranks.contains(-1)) {
          throw StateError('Unexpected Bus 18 morning stops');
        }
        loadedStops.sort((a, b) => rank(a).compareTo(rank(b)));
      }

      final restoredStop =
          restoreStopId != null &&
              loadedStops.any((s) => s != loadedStops.last && s['id'].toString() == restoreStopId)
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
        routeError = 'Unable to load stops. Select the bus again to retry.';
      });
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

    final bus = selectedBus!;
    final stop = selectedStop!;
    final route = List<Map<String, dynamic>>.of(stops);
    final selection = route.where((s) => s['id'].toString() == stop);
    if (selection.isEmpty || loadingStops || refreshing) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BusTrackingPage(
          busId: bus,
          stopName: selection.first['stop_name'].toString(),
          stops: route,
          selectedStopId: stop,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: !(const bool.fromEnvironment('AU_GO_DEMO')) ? null : FloatingActionButton.extended(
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
                              'AU Go',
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
                            items: stops.where((s) => s != stops.last).map((stop) {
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
                    const Text('Bus 18 pilot  •  Live GPS only. Pickup alerts are off.',
                      textAlign: TextAlign.center, style: TextStyle(color: muted),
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

class _BusTrackingPageState extends State<BusTrackingPage> with WidgetsBindingObserver {
  final motion = LiveSpeed();
  Timer? speedExpiry;
  int screenGeneration = 0;

  void resetMotion() {
    speedExpiry?.cancel();
    motion.reset();
    busSpeedKmh = 0;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted || widget.demoMode) return;
    if (state == AppLifecycleState.resumed || state == AppLifecycleState.paused) {
      screenGeneration++;
      setState(resetMotion);
      if (state == AppLifecycleState.resumed) unawaited(loadBusLocation());
    }
  }

  final MapController mapController = MapController();
  TrackingLabels get labels => TrackingLabels(demo: widget.demoMode);

  Timer? refreshTimer;

  LatLng? busPosition;

  String? lastUpdated;
  String? locationError;

  double? busSpeedKmh = 0;

  bool trackingActive = false;
  bool loadingLocation = true;
  bool requestInProgress = false;
  bool hasCenteredMap = false;

  DateTime? lastProcessedGpsAt;

  final Set<String> crossedStopIds = {};

  static const double fallbackSpeedKmh = 20;

  String? activeTrip;
  Timer? expiry;
  int routeGeneration = 0;

  String progressKey(String id) => 'au_go_progress_${widget.busId}_$id';

  Future<void> selectTrip(String? id) async {
    if (activeTrip == id) return;
    activeTrip = id;
    inbound?.reset();
    routeLinePoints = inbound?.points ?? orderedPositions;
    crossedStopIds.clear();
    lastProcessedGpsAt = null;
    lastUpdated = null;
    hasCenteredMap = false;
    clearBusLocation('Waiting for a GPS fix.');
    if (id == null || id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || activeTrip != id) return;
    final count = (prefs.getInt(progressKey(id)) ?? 0).clamp(0, trackingStops.length).toInt();
    setState(() {
      crossedStopIds.addAll(trackingStops.take(count).map((s) => s['id'].toString()));
      routeLinePoints = orderedPositions.skip(count).toList();
    });
  }

  Future<void> saveProgress() async {
    final id = activeTrip;
    if (widget.demoMode || id == null || id.isEmpty) return;
    final count = crossedStopIds.length;
    final prefs = await SharedPreferences.getInstance();
    final key = progressKey(id);
    if (count > (prefs.getInt(key) ?? 0)) await prefs.setInt(key, count);
  }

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
  CampusPath? inbound;
  DateTime? lastFullRouteRequestAt;
  late final List<LatLng> orderedPositions = trackingStops.map(stopPosition).whereType<LatLng>().toList();

  static const LatLng defaultCenter = LatLng(17.43, 78.65);

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    if (!widget.demoMode) {
      routeLinePoints = orderedPositions;
      routeLineError = 'Pickup order shown while the road route loads.';
    }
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
    final lastAt = lastProcessedGpsAt;
    if (lastAt != null && !recordedAt.isAfter(lastAt)) return;

    final path = inbound;
    if (path != null) {
      path.advance(currentPosition, orderedPositions.last,
          elapsed: lastAt == null ? null : recordedAt.difference(lastAt));
      applyProgress(path);
    } else {
      // Before the road is loaded only advance at a known stop.
      for (int i = 0; i < trackingStops.length; i++) {
        final position = stopPosition(trackingStops[i]);
        if (position != null && calculateDistanceKm(position, currentPosition) <= 0.07) {
          final complete = i == trackingStops.length - 1;
          final count = complete ? i + 1 : i;
          for (final stop in trackingStops.take(count)) {
            crossedStopIds.add(stop['id'].toString());
          }
          routeLinePoints = orderedPositions.skip(crossedStopIds.length).toList();
          break;
        }
      }
    }
    lastProcessedGpsAt = recordedAt;
  }

  void applyProgress(CampusPath path) {
    routeLinePoints = path.remaining;
    for (final stop in trackingStops.take(path.passed)) {
      crossedStopIds.add(stop['id'].toString());
    }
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
    final generation = routeGeneration;
    final targetStop = nextUpcomingStop;
    final targetPosition = nextUpcomingStopPosition;

    if (targetStop == null) {
      if (!mounted || generation != routeGeneration) return;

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
      if (!mounted || generation != routeGeneration) return;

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

      if (!mounted || generation != routeGeneration) return;

      if (nextUpcomingStop?['id'].toString() != targetId) return;

      setState(() {
        roadDistanceKm = distanceMeters / 1000;
        roadRoutePoints = points;
        roadRouteError = null;
        routeLoading = false;
      });
    } catch (e) {
      if (!mounted || generation != routeGeneration) return;

      if (nextUpcomingStop?['id'].toString() == targetId) {
        setState(() {
          roadRouteError = 'Road ETA is temporarily unavailable.';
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

  Future<void> loadFullRouteLine() async {
    if (fullRouteRequestInProgress || inbound != null) return;
    if (orderedPositions.length != trackingStops.length || orderedPositions.length < 2) {
      routeLineError = 'Route coordinates unavailable.';
      return;
    }
    final now = DateTime.now();
    if (lastFullRouteRequestAt != null &&
        now.difference(lastFullRouteRequestAt!) < const Duration(seconds: 45)) {
      return;
    }
    fullRouteRequestInProgress = true;
    lastFullRouteRequestAt = now;

    try {
      // Always route from the first pickup through the ordered stops to campus.
      // The changing GPS position is never a waypoint in the inbound path.
      final coordinates = orderedPositions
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

      final path = CampusPath(points, orderedPositions);
      final current = busPosition;
      if (current != null) {
        path.advance(current, orderedPositions.last);
      }
      setState(() {
        inbound = path;
        applyProgress(path);
        routeLineError = null;
      });
      unawaited(saveProgress().catchError((Object _) {}));
      if (current != null) unawaited(loadRoadRoute(current));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        routeLineError = 'Approximate pickup order only. Retrying the road route.';
      });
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
      expiry?.cancel();
      routeGeneration++;
      lastRouteRequestAt = null;
      roadRouteError = null;
      busPosition = null;

      resetMotion();
      busSpeedKmh = null;
      trackingActive = false;
      loadingLocation = false;
      locationError = message;

      roadDistanceKm = null;
      roadRoutePoints = [];
      routeLoading = false;

      routeLinePoints = inbound?.remaining ?? orderedPositions.skip(crossedStopIds.length).toList();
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
    unawaited(loadFullRouteLine());
    if (requestInProgress) return;

    requestInProgress = true;
    final generation = screenGeneration;

    try {
      const timeout = Duration(seconds: 8);
      final trip = await supabase.from('trips').select('id, bus_locations(latitude, longitude, speed, accuracy, recorded_at)')
          .eq('bus_id', widget.busId).eq('status', 'active')
          .maybeSingle().timeout(timeout);
      if (!mounted || generation != screenGeneration) return;
      final id = trip?['id']?.toString();
      await selectTrip(id);
      if (!mounted || generation != screenGeneration) return;
      if (id == null || id.isEmpty) {
        clearBusLocation('No active trip for Bus ${widget.busId}.');
        return;
      }
      final response = tripFix(trip?['bus_locations']);
      if (response == null) {
        clearBusLocation('Trip started. Waiting for the first GPS update.');
        return;
      }
      final recordedAt = DateTime.tryParse(response['recorded_at'].toString());
      final ttl = remainingLifetime(recordedAt, DateTime.now().toUtc(), lastProcessedGpsAt);
      if (recordedAt == null || ttl == null) {
        clearBusLocation('Waiting for fresh GPS.');
        return;
      }
      final latitude = toDouble(response['latitude']);
      final longitude = toDouble(response['longitude']);
      final speedMps = toDouble(response['speed']);

      if (latitude == null ||
          longitude == null ||
          !latitude.isFinite || !longitude.isFinite ||
          latitude < -90 ||
          latitude > 90 ||
          longitude < -180 ||
          longitude > 180) {
        clearBusLocation('Invalid bus GPS coordinates.');
        return;
      }

      final newPosition = LatLng(latitude, longitude);

      final now = DateTime.now().toUtc();
      final speed = motion.update(newPosition, recordedAt, now, speedMps,
          accuracy: toDouble(response['accuracy']));
      speedExpiry?.cancel();
      if (speed > 0) {
        speedExpiry = Timer(motion.remaining(now), () {
          if (mounted) setState(resetMotion);
        });
      }
      expiry?.cancel();
      expiry = Timer(ttl, () => clearBusLocation('Waiting for fresh GPS.'));
      updateStopProgress(newPosition, recordedAt);
      unawaited(saveProgress().catchError((Object _) {}));

      if (!mounted) return;

      setState(() {
        busPosition = newPosition;
        busSpeedKmh = speed;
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

    } catch (e) {
      if (!mounted) return;
      clearBusLocation('Location unavailable. Retrying automatically.');
    } finally {
      requestInProgress = false;
    }
  }

  // --------------------------------------------------
  // MAP STOP MARKERS
  // --------------------------------------------------

  List<Marker> directionMarkers() {
    final markers = <Marker>[];
    double distance = 0;
    double target = 300;
    for (int i = 1; i < routeLinePoints.length; i++) {
      final a = routeLinePoints[i - 1], b = routeLinePoints[i];
      final length = calculateDistanceKm(a, b) * 1000;
      if (length <= 0) continue;
      while (target <= distance + length && markers.length < 45) {
        final f = (target - distance) / length;
        final angle = atan2((b.longitude - a.longitude) * cos(a.latitude * pi / 180),
                            b.latitude - a.latitude);
        markers.add(Marker(
          point: LatLng(a.latitude + f * (b.latitude - a.latitude),
              a.longitude + f * (b.longitude - a.longitude)),
          width: 18, height: 18,
          child: IgnorePointer(child: DecoratedBox(
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xff123f82)),
            child: Transform.rotate(angle: angle,
              child: const Icon(Icons.keyboard_arrow_up, size: 18, color: Colors.white)),
          )),
        ));
        target += 750;
      }
      distance += length;
    }
    return markers;
  }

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
        label = 'YOUR PICKUP \u2713';
      } else if (isCrossed) {
        label = '${stop['stop_name']} \u2713';
      } else if (isNext && isSelected) {
        label = 'YOUR PICKUP \u2022 NEXT';
      } else if (isNext) {
        label = '${stop['stop_name']} \u2022 NEXT';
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

    if (nextStop == null && (activeTrip != null || widget.demoMode)) {
      headline = 'Destination reached';
      supporting = 'The bus has completed the route.';
    } else if (busPosition == null) {
      headline = widget.demoMode ? 'Preparing demo' : 'Waiting for bus GPS';
      supporting = widget.demoMode
          ? 'Waiting for the simulated route.'
          : locationError ?? 'Next stop is based on last known trip progress.';
    } else if (nextStop == null) {
      headline = 'Route completed';
      supporting = 'The bus has crossed all route stops.';
    } else if (nextUpcomingStopPosition == null) {
      headline = 'Coordinates unavailable';
      supporting = 'GPS coordinates are missing for $nextName.';
    } else if (!widget.demoMode && !motion.confirmed) {
      headline = 'Checking movement';
      supporting = 'Waiting for a second fresh GPS position.';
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
          '${labels.distance(roadDistanceKm!)}';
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
            activeTrip == null && !widget.demoMode && busPosition == null
                ? 'Waiting for active trip'
                : (nextName ?? 'Destination reached'),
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
                    : busSpeedKmh == 0 ? '0 km/h' : '${busSpeedKmh!.toStringAsFixed(1)} km/h',
                style: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            labels.etaNote,
            style: const TextStyle(color: muted, fontSize: 10, height: 1.4),
          ),
          if (routeLoading) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(color: navy, minHeight: 2),
          ],
          if (routeLineError != null) ...[
            const SizedBox(height: 8),
            Text(routeLineError!, style: const TextStyle(color: orange, fontSize: 11)),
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
    WidgetsBinding.instance.removeObserver(this);
    speedExpiry?.cancel();
    expiry?.cancel();
    refreshTimer?.cancel();
    super.dispose();
  }

  // --------------------------------------------------
  // TRACKING PAGE UI
  // --------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final center = busPosition ?? selectedStopPosition ?? defaultCenter;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7F9),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.demoMode ? 'Demo ride' : 'Bus ${widget.busId}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Text(
              widget.demoMode ? labels.subtitle : 'PICKUPS  →  ANURAG UNIVERSITY',
              style: const TextStyle(
                fontSize: 9,
                letterSpacing: 1,
                color: Color(0xFFD7E0E9),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Show route to campus',
            icon: const Icon(Icons.route_outlined),
            onPressed: orderedPositions.length < 2 ? null : () {
              mapController.fitCamera(CameraFit.coordinates(
                coordinates: orderedPositions,
                padding: const EdgeInsets.fromLTRB(34, 48, 34, 78),
              ));
            },
          ),
          IconButton(
            tooltip: widget.demoMode ? 'Advance demo' : 'Refresh location',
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
                  options: MapOptions(
                    initialCenter: center, initialZoom: 13,
                    initialCameraFit: orderedPositions.length < 2 ? null : CameraFit.coordinates(
                      coordinates: orderedPositions, padding: const EdgeInsets.fromLTRB(34, 48, 34, 78),
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.busmate_app',
                    ),

                    if (inbound != null && inbound!.metres > 0 && trackingActive)
                      PolylineLayer(polylines: [
                        Polyline(points: inbound!.points, strokeWidth: 4, color: const Color(0xff99aab8)),
                      ]),
                    if (routeLinePoints.length >= 2)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: routeLinePoints,
                            strokeWidth: 5,
                            color: const Color(0xff123f82),
                          ),
                        ],
                      ),

                    if (widget.demoMode && roadRoutePoints.length >= 2)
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
                        ...directionMarkers(),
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
                          labels.gpsBadge(trackingActive),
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
                Positioned(left: 12, right: 72, bottom: 28, child: buildMapLegend()),
                const Positioned(
                  bottom: 0, left: 0,
                  child: ColoredBox(
                    color: Colors.white,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text('© OpenStreetMap contributors', style: TextStyle(fontSize: 11)),
                    ),
                  ),
                ),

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
                                labels.status(trackingActive),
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
                      'AU Go \u2022 Anurag University Transport',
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
