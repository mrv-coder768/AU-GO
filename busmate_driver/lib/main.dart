import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fl_location/fl_location.dart' as fl;
import 'package:http/http.dart' as http;

// --------------------------------------------------
// SUPABASE
// --------------------------------------------------

const String supabaseUrl = 'https://kqieevynsnrjwtmbrjun.supabase.co';

const String supabaseKey = 'sb_publishable_B6zwL2jDYT6dXM-Rhy2Dtg_fzZaovzD';

final supabase = Supabase.instance.client;

// --------------------------------------------------
// BUS LOGIN CONFIGURATION
// --------------------------------------------------

const List<String> validBuses = ['11', '18', '44', '56', '63'];

String emailForBus(String busNumber) {
  return 'bus$busNumber@augo.app';
}

// --------------------------------------------------
// INDIA TIME
// --------------------------------------------------

bool isValidGpsReading(double latitude, double longitude, double accuracy) {
  return latitude.isFinite &&
      longitude.isFinite &&
      accuracy.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180 &&
      accuracy >= 0 &&
      accuracy <= 100;
}

bool isTrackingClosed(DateTime istTime) {
  return istTime.hour >= 10;
}

DateTime indiaNow() {
  return DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
}

bool beforeTrackingTime() {
  final now = indiaNow();
  return now.hour < 6 || (now.hour == 6 && now.minute < 30);
}

// --------------------------------------------------
// BACKGROUND SERVICE CALLBACK
// --------------------------------------------------

@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(BusMateTaskHandler());
}

// --------------------------------------------------
// BACKGROUND GPS SERVICE
// --------------------------------------------------

class BusMateTaskHandler extends TaskHandler {
  StreamSubscription<fl.Location>? locationSubscription;

  String? accessToken;
  String? refreshToken;

  String? driverId;
  String? busId;
  String? routeId;
  String? tripId;

  bool configured = false;
  bool uploading = false;
  bool stopping = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    FlutterForegroundTask.updateService(
      notificationTitle: 'AU GO GPS is running',
      notificationText: 'Waiting for location updates...',
    );

    try {
      locationSubscription = fl.FlLocation.getLocationStream().listen(
        (location) {
          unawaited(handleLocation(location));
        },
        onError: (error) {
          FlutterForegroundTask.sendDataToMain({
            'type': 'error',
            'message': error.toString(),
          });

          FlutterForegroundTask.updateService(
            notificationTitle: 'AU GO GPS error',
            notificationText: error.toString(),
          );
        },
      );
    } catch (e) {
      FlutterForegroundTask.sendDataToMain({
        'type': 'error',
        'message': e.toString(),
      });
    }
  }

  // RECEIVE DATA FROM MAIN APP

  @override
  void onReceiveData(Object data) {
    if (data is! Map) return;

    final message = Map<String, dynamic>.from(data);

    if (message['type'] == 'configure') {
      accessToken = message['accessToken']?.toString();
      refreshToken = message['refreshToken']?.toString();

      driverId = message['driverId']?.toString();
      busId = message['busId']?.toString();
      routeId = message['routeId']?.toString();

      configured =
          accessToken != null &&
          accessToken!.isNotEmpty &&
          refreshToken != null &&
          refreshToken!.isNotEmpty &&
          driverId != null &&
          busId != null &&
          routeId != null;

      FlutterForegroundTask.sendDataToMain({
        'type': 'configured',
        'success': configured,
      });
    }

    if (message['type'] == 'trip') {
      tripId = message['tripId']?.toString();

      FlutterForegroundTask.updateService(
        notificationTitle: 'AU GO trip tracking',
        notificationText: 'Trip confirmed. GPS is running.',
      );
    }

    if (message['type'] == 'stop') {
      stopping = true;
      tripId = null;

      unawaited(locationSubscription?.cancel());
      locationSubscription = null;

      FlutterForegroundTask.updateService(
        notificationTitle: 'AU GO GPS stopped',
        notificationText: 'Trip tracking has ended.',
      );
    }
  }

  // LOCATION RECEIVED

  Future<void> handleLocation(fl.Location location) async {
    if (!isValidGpsReading(
      location.latitude,
      location.longitude,
      location.accuracy,
    )) {
      return;
    }
    if (stopping) return;

    FlutterForegroundTask.sendDataToMain({
      'type': 'location',
      'latitude': location.latitude,
      'longitude': location.longitude,
      'speed': location.speed,
      'accuracy': location.accuracy,
    });

    if (!configured || uploading) return;

    if (isTrackingClosed(indiaNow())) {
      return;
    }

    if (beforeTrackingTime() && (tripId == null || tripId!.isEmpty)) {
      FlutterForegroundTask.updateService(
        notificationTitle: 'AU GO GPS ready',
        notificationText: 'Automatic live tracking starts at 6:30 AM.',
      );
      return;
    }

    uploading = true;

    try {
      if (tripId != null && tripId!.isNotEmpty) {
        await uploadTripLocation(location);
      } else {
        await uploadLiveLocation(location);
      }

      FlutterForegroundTask.sendDataToMain({'type': 'uploaded'});

      FlutterForegroundTask.updateService(
        notificationTitle: 'AU GO GPS is running',
        notificationText: tripId == null || tripId!.isEmpty
            ? 'Live bus location uploaded.'
            : 'Trip and live bus location uploaded.',
      );
    } catch (e) {
      FlutterForegroundTask.sendDataToMain({
        'type': 'upload_error',
        'message': e.toString(),
      });

      FlutterForegroundTask.updateService(
        notificationTitle: 'AU GO upload error',
        notificationText: 'Check internet connection.',
      );
    } finally {
      uploading = false;
    }
  }

  // REFRESH SUPABASE SESSION

  Future<bool> refreshSession() async {
    if (refreshToken == null || refreshToken!.isEmpty) {
      return false;
    }

    try {
      final response = await http.post(
        Uri.parse('$supabaseUrl/auth/v1/token?grant_type=refresh_token'),
        headers: {'apikey': supabaseKey, 'Content-Type': 'application/json'},
        body: jsonEncode({'refresh_token': refreshToken}),
      );

      if (response.statusCode != 200) {
        return false;
      }

      final result = jsonDecode(response.body);

      accessToken = result['access_token']?.toString();
      refreshToken = result['refresh_token']?.toString();

      return accessToken != null && refreshToken != null;
    } catch (_) {
      return false;
    }
  }

  // AUTHENTICATED REST REQUEST

  Future<http.Response> restRequest({
    required String method,
    required Uri uri,
    Map<String, dynamic>? body,
  }) async {
    Future<http.Response> send() async {
      final headers = {
        'apikey': supabaseKey,
        'Authorization': 'Bearer $accessToken',
        'Content-Type': 'application/json',
        'Prefer': 'resolution=merge-duplicates,return=minimal',
      };

      if (method == 'PATCH') {
        return http.patch(uri, headers: headers, body: jsonEncode(body));
      }

      return http.post(uri, headers: headers, body: jsonEncode(body));
    }

    var response = await send().timeout(const Duration(seconds: 15));

    if (response.statusCode == 401) {
      final refreshed = await refreshSession();

      if (!refreshed) {
        throw Exception('Session expired. Please login again.');
      }

      response = await send().timeout(const Duration(seconds: 15));
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Supabase error ${response.statusCode}: ${response.body}',
      );
    }

    return response;
  }

  // UPLOAD LIVE LOCATION

  Future<void> uploadLiveLocation(fl.Location location) async {
    final uri = Uri.parse(
      '$supabaseUrl/rest/v1/driver_live_locations',
    ).replace(queryParameters: {'on_conflict': 'bus_id'});

    await restRequest(
      method: 'POST',
      uri: uri,
      body: {
        'bus_id': busId,
        'driver_id': driverId,
        'route_id': routeId,
        'latitude': location.latitude,
        'longitude': location.longitude,
        'speed': location.speed,
        'accuracy': location.accuracy,
        'recorded_at': DateTime.now().toUtc().toIso8601String(),
        'tracking_active': true,
      },
    );
  }

  // UPLOAD LOCATION AFTER START TRIP

  Future<void> uploadTripLocation(fl.Location location) async {
    final liveUri = Uri.parse(
      '$supabaseUrl/rest/v1/driver_live_locations',
    ).replace(queryParameters: {'on_conflict': 'bus_id'});

    await restRequest(
      method: 'POST',
      uri: liveUri,
      body: {
        'bus_id': busId,
        'driver_id': driverId,
        'route_id': routeId,
        'latitude': location.latitude,
        'longitude': location.longitude,
        'speed': location.speed,
        'accuracy': location.accuracy,
        'recorded_at': DateTime.now().toUtc().toIso8601String(),
        'tracking_active': true,
      },
    );

    final tripUri = Uri.parse(
      '$supabaseUrl/rest/v1/bus_locations',
    ).replace(queryParameters: {'on_conflict': 'trip_id'});

    await restRequest(
      method: 'POST',
      uri: tripUri,
      body: {
        'trip_id': tripId,
        'latitude': location.latitude,
        'longitude': location.longitude,
        'speed': location.speed,
        'accuracy': location.accuracy,
        'recorded_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    // GPS continues until the driver ends tracking.
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    stopping = true;
    await locationSubscription?.cancel();
    locationSubscription = null;
  }
}

// --------------------------------------------------
// APP INITIALIZATION
// --------------------------------------------------

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterForegroundTask.initCommunicationPort();

  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);

  FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(
      channelId: 'busmate_tracking',
      channelName: 'AU GO GPS Tracking',
      channelDescription: 'Notification while bus GPS is active.',
      onlyAlertOnce: true,
    ),
    iosNotificationOptions: const IOSNotificationOptions(
      showNotification: false,
      playSound: false,
    ),
    foregroundTaskOptions: ForegroundTaskOptions(
      eventAction: ForegroundTaskEventAction.repeat(60000),
      autoRunOnBoot: false,
      allowWakeLock: true,
      allowWifiLock: true,
    ),
  );

  runApp(const BusMateDriverApp());
}

// --------------------------------------------------
// APP
// --------------------------------------------------

class BusMateDriverApp extends StatelessWidget {
  const BusMateDriverApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AU GO Driver',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const DriverStartupScreen(),
    );
  }
}

// --------------------------------------------------
// LOAD DRIVER DETAILS
// --------------------------------------------------

Future<Map<String, dynamic>> loadDriverDetails() async {
  final user = supabase.auth.currentUser;

  if (user == null) {
    throw Exception('Please login.');
  }

  final driver = await supabase
      .from('drivers')
      .select('driver_id, driver_name')
      .eq('auth_user_id', user.id)
      .maybeSingle();

  if (driver == null) {
    throw Exception('Driver profile not found.');
  }

  final assignment = await supabase
      .from('driver_assignments')
      .select('bus_id, route_id')
      .eq('driver_id', driver['driver_id'])
      .eq('is_active', true)
      .maybeSingle();

  if (assignment == null) {
    throw Exception('No active bus assignment found.');
  }

  return {
    'driverId': driver['driver_id'].toString(),
    'driverName': driver['driver_name'].toString(),
    'busId': assignment['bus_id'].toString(),
    'routeId': assignment['route_id'].toString(),
  };
}

// --------------------------------------------------
// RESTORE LOGIN SESSION
// --------------------------------------------------

class DriverStartupScreen extends StatefulWidget {
  const DriverStartupScreen({super.key});

  @override
  State<DriverStartupScreen> createState() => _DriverStartupScreenState();
}

class _DriverStartupScreenState extends State<DriverStartupScreen> {
  bool loading = true;
  Widget? nextScreen;

  @override
  void initState() {
    super.initState();
    restoreSession();
  }

  Future<void> restoreSession() async {
    try {
      if (supabase.auth.currentSession == null) {
        nextScreen = const DriverLoginScreen();
      } else {
        final details = await loadDriverDetails();

        nextScreen = DriverDashboard(
          driverId: details['driverId'],
          driverName: details['driverName'],
          busId: details['busId'],
          routeId: details['routeId'],
        );
      }
    } catch (e) {
      await supabase.auth.signOut();
      nextScreen = const DriverLoginScreen();
    }

    if (mounted) {
      setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return nextScreen ?? const DriverLoginScreen();
  }
}

// --------------------------------------------------
// DRIVER LOGIN - BUS NUMBER AND PASSWORD
// --------------------------------------------------

class DriverLoginScreen extends StatefulWidget {
  const DriverLoginScreen({super.key});

  @override
  State<DriverLoginScreen> createState() => _DriverLoginScreenState();
}

class _DriverLoginScreenState extends State<DriverLoginScreen> {
  final busController = TextEditingController();
  final passwordController = TextEditingController();

  bool loading = false;
  bool obscurePassword = true;

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> login() async {
    final busNumber = busController.text.trim();
    final password = passwordController.text.trim();

    if (!validBuses.contains(busNumber)) {
      showMessage('Enter a valid assigned bus number.');
      return;
    }

    if (password.isEmpty) {
      showMessage('Enter your password.');
      return;
    }

    final email = emailForBus(busNumber);

    setState(() => loading = true);

    try {
      await supabase.auth.signInWithPassword(email: email, password: password);

      final details = await loadDriverDetails();

      if (details['busId'].toString() != busNumber) {
        await supabase.auth.signOut();

        throw Exception('This account is not assigned to Bus $busNumber.');
      }

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => DriverDashboard(
            driverId: details['driverId'],
            driverName: details['driverName'],
            busId: details['busId'],
            routeId: details['routeId'],
          ),
        ),
      );
    } on AuthException catch (e) {
      showMessage(e.message);
    } catch (e) {
      await supabase.auth.signOut();
      showMessage('Login failed: $e');
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  @override
  void dispose() {
    busController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.teal.shade50,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(
                    Icons.directions_bus,
                    size: 75,
                    color: Colors.teal,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'AU GO DRIVER',
                    style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Driver Login',
                    style: TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                  const SizedBox(height: 25),

                  TextField(
                    controller: busController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Assigned Bus Number',
                      hintText: 'Example: 18',
                      prefixIcon: Icon(Icons.directions_bus),
                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 18),

                  TextField(
                    controller: passwordController,
                    obscureText: obscurePassword,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock),
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        onPressed: () {
                          setState(() {
                            obscurePassword = !obscurePassword;
                          });
                        },
                        icon: Icon(
                          obscurePassword
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                      ),
                    ),
                    onSubmitted: (_) => login(),
                  ),

                  const SizedBox(height: 25),

                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: loading ? null : login,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal,
                        foregroundColor: Colors.white,
                      ),
                      child: loading
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              'LOGIN',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------
// DRIVER DASHBOARD
// --------------------------------------------------

class DriverDashboard extends StatefulWidget {
  final String driverId;
  final String driverName;
  final String busId;
  final String routeId;

  const DriverDashboard({
    super.key,
    required this.driverId,
    required this.driverName,
    required this.busId,
    required this.routeId,
  });

  @override
  State<DriverDashboard> createState() => _DriverDashboardState();
}

class _DriverDashboardState extends State<DriverDashboard> {
  bool tripStarted = false;
  bool starting = false;
  bool finishing = false;
  bool gpsReady = false;
  bool checking = false;
  bool mapReady = false;
  bool serviceReady = false;

  String tripStatus = 'Waiting for driver';
  String gpsStatus = 'GPS not connected';
  String issue = 'No issues reported';

  String? currentTripId;

  LatLng? currentLatLng;
  double currentSpeed = 0;
  double currentAccuracy = 0;

  Timer? checkTimer;

  final MapController mapController = MapController();

  @override
  void initState() {
    super.initState();

    FlutterForegroundTask.addTaskDataCallback(onReceiveTaskData);

    initializeDashboard();

    checkTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => checkExistingTrip(),
    );
  }

  // SHOW MESSAGE

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
    );
  }

  // INITIALIZE SERVICE AND SESSION

  Future<void> initializeDashboard() async {
    try {
      await startBackgroundTracking();
      await checkExistingTrip();
    } catch (e) {
      if (mounted) {
        setState(() {
          gpsStatus = 'GPS permission required';
        });

        showMessage(e.toString());
      }
    }
  }

  // PERMISSIONS

  Future<void> checkLocationPermission() async {
    final enabled = await fl.FlLocation.isLocationServicesEnabled;

    if (!enabled) {
      throw Exception('Please enable phone location.');
    }

    var permission = await fl.FlLocation.checkLocationPermission();

    if (permission == fl.LocationPermission.denied) {
      permission = await fl.FlLocation.requestLocationPermission();
    }

    if (permission == fl.LocationPermission.whileInUse) {
      permission = await fl.FlLocation.requestLocationPermission();
    }

    if (permission == fl.LocationPermission.denied ||
        permission == fl.LocationPermission.deniedForever) {
      throw Exception('Location permission is required.');
    }

    if (permission != fl.LocationPermission.always) {
      throw Exception(
        'Please enable Allow all the time in phone location settings.',
      );
    }

    final notificationPermission =
        await FlutterForegroundTask.checkNotificationPermission();

    if (notificationPermission != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
  }

  // START BACKGROUND GPS SERVICE

  Future<void> startBackgroundTracking() async {
    await checkLocationPermission();

    if (!await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.startService(
        serviceId: 256,
        notificationTitle: 'AU GO GPS is running',
        notificationText: 'Waiting for tracking activation...',
        callback: startCallback,
      );
    }

    sendConfiguration();

    if (mounted) {
      setState(() {
        serviceReady = true;
        gpsStatus = beforeTrackingTime()
            ? 'GPS ready - automatic tracking at 6:30 AM'
            : 'Background GPS running';
      });
    }
  }

  // SEND AUTHENTICATION TO BACKGROUND SERVICE

  void sendConfiguration() {
    final session = supabase.auth.currentSession;

    if (session == null) {
      showMessage('Please login again.');
      return;
    }

    FlutterForegroundTask.sendDataToTask({
      'type': 'configure',
      'accessToken': session.accessToken,
      'refreshToken': session.refreshToken,
      'driverId': widget.driverId,
      'busId': widget.busId,
      'routeId': widget.routeId,
    });
  }

  // RECEIVE GPS FROM BACKGROUND SERVICE

  void onReceiveTaskData(Object data) {
    if (!mounted || data is! Map) return;

    final message = Map<String, dynamic>.from(data);

    if (message['type'] == 'configured') {
      setState(() {
        serviceReady = message['success'] == true;
      });
    }

    if (message['type'] == 'location') {
      final latitude = (message['latitude'] as num).toDouble();

      final longitude = (message['longitude'] as num).toDouble();

      final speed = (message['speed'] as num).toDouble();

      final accuracy = (message['accuracy'] as num).toDouble();

      setState(() {
        currentLatLng = LatLng(latitude, longitude);
        currentSpeed = speed;
        currentAccuracy = accuracy;
        gpsReady = true;
        gpsStatus = beforeTrackingTime()
            ? 'GPS connected - waiting for 6:30 AM'
            : 'Live GPS connected';
      });

      if (mapReady) {
        try {
          mapController.move(LatLng(latitude, longitude), 16);
        } catch (_) {}
      }
    }

    if (message['type'] == 'uploaded') {
      setState(() {
        gpsReady = true;
        gpsStatus = 'GPS connected - Supabase updated';
      });
    }

    if (message['type'] == 'upload_error' || message['type'] == 'error') {
      setState(() {
        gpsStatus = 'GPS running - upload error';
      });

      if (message['message'] != null) {
        showMessage(message['message'].toString());
      }
    }
  }

  // FIND EXISTING ACTIVE TRIP

  Future<void> checkExistingTrip() async {
    if (checking) return;

    checking = true;

    try {
      final trip = await supabase
          .from('trips')
          .select('id, started_at, driver_id')
          .eq('bus_id', widget.busId)
          .eq('driver_id', widget.driverId)
          .eq('status', 'active')
          .order('started_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (!mounted) return;

      if (trip != null) {
        final id = trip['id'].toString();

        if (currentTripId != id) {
          currentTripId = id;

          FlutterForegroundTask.sendDataToTask({'type': 'trip', 'tripId': id});
        }

        setState(() {
          tripStatus = 'Trip started';
          tripStarted = true;
        });
      } else {
        setState(() {
          tripStarted = false;
          currentTripId = null;
          tripStatus = 'Waiting for driver';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          tripStatus = 'Unable to check trip';
        });
      }
    } finally {
      checking = false;
    }
  }

  // START TRIP - DUPLICATE PROTECTION

  Future<void> startTrip() async {
    if (starting || tripStarted || finishing) return;

    setState(() => starting = true);

    try {
      if (!serviceReady || !await FlutterForegroundTask.isRunningService) {
        await startBackgroundTracking();
      } else {
        sendConfiguration();
      }

      final existingTrip = await supabase
          .from('trips')
          .select('id, driver_id')
          .eq('bus_id', widget.busId)
          .eq('status', 'active')
          .maybeSingle();

      if (existingTrip != null) {
        if (existingTrip['driver_id'].toString() != widget.driverId) {
          throw Exception(
            'This bus already has an active trip assigned to another driver.',
          );
        }

        currentTripId = existingTrip['id'].toString();

        FlutterForegroundTask.sendDataToTask({
          'type': 'trip',
          'tripId': currentTripId,
        });

        setState(() {
          tripStarted = true;
          tripStatus = 'Trip already active';
        });

        showMessage('Your existing active trip has been restored.');

        return;
      }

      try {
        final trip = await supabase
            .from('trips')
            .insert({
              'driver_id': widget.driverId,
              'route_id': widget.routeId,
              'bus_id': widget.busId,
              'status': 'active',
              'started_at': DateTime.now().toUtc().toIso8601String(),
            })
            .select('id')
            .single();

        currentTripId = trip['id'].toString();
      } catch (_) {
        final activeTrip = await supabase
            .from('trips')
            .select('id, driver_id')
            .eq('bus_id', widget.busId)
            .eq('status', 'active')
            .maybeSingle();

        if (activeTrip == null ||
            activeTrip['driver_id'].toString() != widget.driverId) {
          rethrow;
        }

        currentTripId = activeTrip['id'].toString();
      }

      FlutterForegroundTask.sendDataToTask({
        'type': 'trip',
        'tripId': currentTripId,
      });

      setState(() {
        tripStarted = true;
        tripStatus = 'Trip started';
      });

      showMessage('Bus ${widget.busId} trip started!');
    } catch (e) {
      showMessage('Could not start trip: $e');

      if (mounted) {
        setState(() {
          tripStarted = false;
          currentTripId = null;
          tripStatus = 'Waiting for driver';
        });
      }
    } finally {
      if (mounted) {
        setState(() => starting = false);
      }
    }
  }

  // RETRY GPS

  Future<void> retryGps() async {
    try {
      if (!await FlutterForegroundTask.isRunningService) {
        await startBackgroundTracking();
      } else {
        sendConfiguration();
      }

      showMessage('GPS service checked again.');
    } catch (e) {
      showMessage('GPS retry failed: $e');
    }
  }

  // STOP GPS

  Future<void> stopGpsTracking() async {
    try {
      await supabase
          .from('driver_live_locations')
          .update({
            'tracking_active': false,
            'recorded_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('bus_id', widget.busId);
    } catch (e) {
      showMessage('Warning: Could not update GPS status in database.');
    }

    FlutterForegroundTask.sendDataToTask({'type': 'stop'});

    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }

    if (mounted) {
      setState(() {
        gpsReady = false;
        gpsStatus = 'GPS stopped';
        serviceReady = false;
      });
    }
  }

  // FINISH TRIP

  Future<void> finishTrip() async {
    if (finishing) return;

    final id = currentTripId;

    if (id == null) {
      showMessage('No active trip found.');
      return;
    }

    setState(() => finishing = true);

    try {
      final result = await supabase
          .from('trips')
          .update({
            'status': 'completed',
            'ended_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', id)
          .eq('driver_id', widget.driverId)
          .eq('status', 'active')
          .select('id')
          .maybeSingle();

      if (result == null) {
        throw Exception('Trip was not active or could not be updated.');
      }

      await stopGpsTracking();

      if (!mounted) return;

      setState(() {
        tripStarted = false;
        currentTripId = null;
        tripStatus = 'Trip completed';
        gpsStatus = 'GPS stopped';
      });

      showMessage('Trip completed successfully.');
    } catch (e) {
      showMessage('Could not complete trip: $e');
    } finally {
      if (mounted) {
        setState(() => finishing = false);
      }
    }
  }

  // REPORT ISSUE

  void reportIssue() {
    setState(() {
      issue = 'Issue reported at ${DateTime.now()}';
    });

    showMessage('Issue recorded on this device.');
  }

  // LOGOUT

  Future<void> logout() async {
    if (tripStarted) {
      showMessage('Please finish your trip before logging out.');
      return;
    }

    checkTimer?.cancel();

    await stopGpsTracking();
    await supabase.auth.signOut();

    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const DriverLoginScreen()),
      (_) => false,
    );
  }

  // LIVE MAP

  Widget buildLiveMap() {
    return SizedBox(
      height: 280,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: FlutterMap(
          mapController: mapController,
          options: MapOptions(
            initialCenter: currentLatLng ?? const LatLng(17.3850, 78.4867),
            initialZoom: 13,
            onMapReady: () {
              mapReady = true;
            },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.busmate_driver',
            ),
            if (currentLatLng != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: currentLatLng!,
                    width: 55,
                    height: 55,
                    child: const Icon(
                      Icons.directions_bus,
                      color: Colors.teal,
                      size: 45,
                    ),
                  ),
                ],
              ),
            ExpandableAttributionLayer(
              adjacentPersistentChild: const Text(
                '\u00A9 OpenStreetMap contributors',
                style: TextStyle(fontSize: 10),
              ),
              expandedBuilder: (context) =>
                  const Text('Map data: OpenStreetMap (ODbL)'),
            ),
          ],
        ),
      ),
    );
  }

  // INFORMATION CARD

  Widget infoCard(String title, String value, IconData icon) {
    return Card(
      child: ListTile(
        leading: Icon(icon, color: Colors.teal, size: 30),
        title: Text(title),
        subtitle: Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  // DASHBOARD UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'AU GO DRIVER',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(onPressed: logout, icon: const Icon(Icons.logout)),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Welcome, ${widget.driverName}',
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 12),

            infoCard(
              'Assigned Bus',
              'Bus ${widget.busId}',
              Icons.directions_bus,
            ),

            infoCard('Assigned Route', widget.routeId, Icons.route),

            infoCard('Trip Status', tripStatus, Icons.trip_origin),

            infoCard('GPS Status', gpsStatus, Icons.gps_fixed),

            const SizedBox(height: 15),

            SizedBox(
              width: double.infinity,
              height: 58,
              child: ElevatedButton.icon(
                onPressed: tripStarted || starting || finishing
                    ? null
                    : startTrip,
                icon: starting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow),
                label: Text(
                  starting ? 'STARTING...' : 'START TRIP',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                ),
              ),
            ),

            const SizedBox(height: 10),

            if (tripStarted)
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton.icon(
                  onPressed: finishing ? null : finishTrip,
                  icon: finishing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.stop),
                  label: Text(
                    finishing ? 'ENDING TRIP...' : 'END TRIP',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),

            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: retryGps,
                icon: const Icon(Icons.refresh),
                label: const Text('RETRY GPS'),
              ),
            ),

            const SizedBox(height: 20),

            const Text(
              'Live Bus Location',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            buildLiveMap(),

            if (currentLatLng != null)
              infoCard(
                'Current Coordinates',
                'Lat: ${currentLatLng!.latitude.toStringAsFixed(6)}\n'
                    'Long: ${currentLatLng!.longitude.toStringAsFixed(6)}\n'
                    'Speed: ${(currentSpeed * 3.6).toStringAsFixed(1)} km/h\n'
                    'Accuracy: ${currentAccuracy.toStringAsFixed(1)} m',
                Icons.location_on,
              ),

            const SizedBox(height: 15),

            OutlinedButton.icon(
              onPressed: reportIssue,
              icon: const Icon(Icons.report_problem),
              label: const Text('REPORT ISSUE'),
            ),

            Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('Latest Report'),
                subtitle: Text(issue),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    checkTimer?.cancel();

    FlutterForegroundTask.removeTaskDataCallback(onReceiveTaskData);

    super.dispose();
  }
}
