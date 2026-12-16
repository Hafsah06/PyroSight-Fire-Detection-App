import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firesafetyapp/app.dart';
import 'package:get_storage/get_storage.dart';
import 'package:firesafetyapp/common/controllers/navigation_controller.dart';
import 'package:firesafetyapp/common/widgets/dashboard/rounded_card.dart';
import 'package:firesafetyapp/common/widgets/dashboard/section_header.dart';
import 'package:firesafetyapp/common/widgets/dashboard/stat_tile.dart';
import 'package:firesafetyapp/common/widgets/dashboard/tinted_info_box.dart';
import 'package:firesafetyapp/data/repositories/authentication/authentication_repository.dart';
import 'package:firesafetyapp/data/repositories/user/user_repository.dart';
import 'package:firesafetyapp/utils/constants/app_color_tokens.dart';
import 'package:firesafetyapp/utils/constants/backend_constants.dart';
import 'package:firesafetyapp/utils/constants/colors.dart';
import 'package:firesafetyapp/utils/constants/sizes.dart';
import 'package:firesafetyapp/utils/helpers/helper_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

// ── Backend URL ───────────────────────────────────────────────────────────────
// Single source of truth lives in utils/constants/backend_constants.dart.
const String _kBaseUrl = kBackendBaseUrl;

// ── Shared risk color/icon mapping (Home banner + Control status card) ────────
Color _riskColorFor(String riskLevel, bool dark) {
  if (riskLevel == 'High Risk') return TAppColors.criticalBg(dark);
  if (riskLevel == 'Medium Risk') return TAppColors.warningBg;
  if (riskLevel == 'Low Risk') return TAppColors.lowRiskBg(dark);
  return Colors.grey;
}

IconData _riskIconFor(String riskLevel) {
  if (riskLevel == 'High Risk') return Icons.local_fire_department;
  if (riskLevel == 'Medium Risk') return Icons.warning_amber_rounded;
  if (riskLevel == 'Low Risk') return Icons.check_circle_rounded;
  return Icons.hourglass_empty;
}

// ── Global app state (shared across screens) ──────────────────────────────────
class _AppState {
  static bool notificationsEnabled = true;
  static List<Map<String, dynamic>> cachedAlerts = [];
  static List<Map<String, String>> emergencyContacts = [
    {'name': 'Fire Brigade', 'phone': '16'},
    {'name': 'Emergency Services', 'phone': '115'},
  ];
  // Mirrors HomePage's live state so other screens (Settings -> System
  // Info, Control's status card) can show it without needing their own
  // polling timer -- HomePage never unmounts (it lives inside the
  // persistent nav IndexedStack) so these stay fresh continuously.
  static bool serverOnline = false;
  static String lastUpdated = '--:--';
  static String riskLevel = 'Loading...';
  static double riskScore = 0.0;

  // User-editable label for the monitored camera/room, persisted locally
  // so it survives app restarts (purely cosmetic -- shown on Home/Settings).
  static String _monitoredLocation =
      GetStorage().read<String>('monitoredLocation') ?? 'Main Camera';
  static String get monitoredLocation => _monitoredLocation;
  static set monitoredLocation(String v) {
    _monitoredLocation = v;
    GetStorage().write('monitoredLocation', v);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Live Camera Feed Widget
// ─────────────────────────────────────────────────────────────────────────────
class LiveCameraFeed extends StatefulWidget {
  const LiveCameraFeed({super.key});

  @override
  State<LiveCameraFeed> createState() => _LiveCameraFeedState();
}

class _LiveCameraFeedState extends State<LiveCameraFeed> {
  final _client = http.Client();
  Uint8List? _frameData;
  Timer? _timer;
  bool _fetching = false;
  bool _connected = false;

  @override
  void initState() {
    super.initState();
    _fetchFrame();
    _timer = Timer.periodic(
      const Duration(milliseconds: 200),
      (_) => _fetchFrame(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _client.close();
    super.dispose();
  }

  Future<void> _fetchFrame() async {
    if (_fetching) return;
    _fetching = true;
    try {
      final request = http.Request('GET', Uri.parse('$_kBaseUrl/frame'));
      final streamed = await _client
          .send(request)
          .timeout(const Duration(milliseconds: 800));
      final bytes = await streamed.stream.toBytes();
      if (streamed.statusCode == 200 && mounted) {
        setState(() {
          _frameData = bytes;
          _connected = true;
        });
      }
    } catch (_) {
      if (mounted && _connected) setState(() => _connected = false);
    } finally {
      _fetching = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_frameData == null) {
      return Container(
        color: Colors.black,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: Colors.white54),
              const SizedBox(height: 12),
              Text(
                _connected ? 'Loading...' : 'Connecting to camera...',
                style: const TextStyle(color: Colors.white54, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }
    return Image.memory(
      _frameData!,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      width: double.infinity,
      height: double.infinity,
    );
  }
}

/// Tappable wrapper around [LiveCameraFeed] -- shows a "tap to expand" hint
/// and opens [_FullScreenCameraPage] on tap, similar to a YouTube video
/// thumbnail expanding to fullscreen.
class _ExpandableCameraPreview extends StatelessWidget {
  const _ExpandableCameraPreview();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const _FullScreenCameraPage())),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const LiveCameraFeed(),
          Positioned(
            right: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.fullscreen,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fullscreen, landscape-rotated camera view -- opened by tapping the live
/// feed preview. Uses the same polling [LiveCameraFeed] widget, just shown
/// edge-to-edge like a video player's fullscreen mode.
class _FullScreenCameraPage extends StatefulWidget {
  const _FullScreenCameraPage();

  @override
  State<_FullScreenCameraPage> createState() => _FullScreenCameraPageState();
}

class _FullScreenCameraPageState extends State<_FullScreenCameraPage> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            const Positioned.fill(child: LiveCameraFeed()),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.circle, color: Colors.redAccent, size: 10),
                      SizedBox(width: 6),
                      Text(
                        'LIVE',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Home Page
// ─────────────────────────────────────────────────────────────────────────────
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _riskLevel = 'Loading...';
  String _riskMessage = '';
  String _scenario = 'normal';
  int _nFire = 0;
  int _nSmoke = 0;
  int _nSpark = 0;
  double _score = 0.0;
  bool _serverOnline = false;
  String _lastUpdated = '--:--';
  Timer? _timer;
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _hasPlayedAlarm = false;
  String _displayName = '';

  @override
  void initState() {
    super.initState();
    _fetchRiskLevel();
    _loadUserName();
    _timer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _fetchRiskLevel(),
    );
  }

  Future<void> _loadUserName() async {
    try {
      final user = await UserRepository().fetchUserDetails();
      if (!mounted) return;
      if (user.fullName.trim().isNotEmpty) {
        setState(() => _displayName = user.fullName.trim());
      }
    } catch (_) {
      // Fall back to the default header text below if this fails.
    }
  }

  // Aggregated from _AppState.cachedAlerts (already kept fresh by the
  // Alerts tab's own polling, since IndexedStack keeps it mounted) --
  // no extra network call needed for this summary.
  ({int total, int critical, int warning}) get _weekSummary {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    int total = 0, critical = 0, warning = 0;
    for (final a in _AppState.cachedAlerts) {
      final raw = a['createdAt'];
      final time = raw is Timestamp ? raw.toDate() : null;
      if (time == null || time.isBefore(cutoff)) continue;
      total++;
      if (a['status'] == 'critical') {
        critical++;
      } else {
        warning++;
      }
    }
    return (total: total, critical: critical, warning: warning);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _fetchRiskLevel() async {
    try {
      final response = await http
          .get(Uri.parse('$_kBaseUrl/current-risk'))
          .timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (!mounted) return;
        final wasOffline = !_serverOnline;
        if (wasOffline) {
          // Backend forgets "who's watching" every time it restarts (it's
          // just an in-memory value) -- re-announce ourselves so new
          // alerts keep getting tagged to this account without needing a
          // fresh login every time the backend bounces.
          AuthenticationRepository.instance.registerViewerWithBackend();
        }
        setState(() {
          _serverOnline = true;
          _riskLevel = data['risk_level'] ?? 'Unknown';
          _scenario = data['scenario'] ?? 'normal';
          _nFire = (data['detections']?['fire'] ?? 0) as int;
          _nSmoke = (data['detections']?['smoke'] ?? 0) as int;
          _nSpark = (data['detections']?['spark'] ?? 0) as int;
          _score = ((data['risk_score'] ?? 0) as num).toDouble();
          _lastUpdated = TimeOfDay.now().format(context);
          _AppState.serverOnline = true;
          _AppState.lastUpdated = _lastUpdated;
          _AppState.riskLevel = _riskLevel;
          _AppState.riskScore = _score;

          if (_riskLevel == 'High Risk') {
            _riskMessage = 'Fire Detected! Take action immediately.';
            if (!_hasPlayedAlarm && _AppState.notificationsEnabled) {
              _playAlarmAndShowAlert();
              _hasPlayedAlarm = true;
            }
          } else if (_riskLevel == 'Medium Risk') {
            _riskMessage = 'Elevated risk detected. Stay alert.';
            _hasPlayedAlarm = false;
          } else {
            _riskMessage = 'Environment is safe.';
            _hasPlayedAlarm = false;
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _serverOnline = false);
      _AppState.serverOnline = false;
    }
  }

  Future<void> _playAlarmAndShowAlert() async {
    try {
      await _audioPlayer.stop();
      await _audioPlayer.setReleaseMode(ReleaseMode.loop);
      await _audioPlayer.setVolume(1.0);
      await _audioPlayer.play(AssetSource('alarm.wav'));
    } catch (e) {
      debugPrint('Alarm audio error: $e');
    }
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.red.shade50,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(
              Icons.local_fire_department,
              color: Colors.red,
              size: 28,
            ),
            const SizedBox(width: 8),
            const Text(
              'High Risk Alert!',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: const Text(
          'Fire detected by the system!\nPlease evacuate immediately and contact emergency services.',
          style: TextStyle(color: Colors.black87),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const _EvacuationGuidePage()),
            ),
            child: const Text(
              'EVACUATION GUIDE',
              style: TextStyle(color: Colors.black87),
            ),
          ),
          TextButton(
            onPressed: () {
              _audioPlayer.stop();
              Navigator.of(context).pop();
            },
            child: const Text('DISMISS', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Color get _riskColor =>
      _riskColorFor(_riskLevel, THelperFunctions.isDarkMode(context));

  // Warning (Medium Risk) uses dark text on its lighter-in-dark-mode
  // background per the design spec; High/Low Risk stay white-on-saturated
  // in both themes.
  Color get _riskFg {
    if (_riskLevel == 'Medium Risk') {
      return TAppColors.warningFg(THelperFunctions.isDarkMode(context));
    }
    return Colors.white;
  }

  IconData get _riskIcon => _riskIconFor(_riskLevel);

  Future<void> _callEmergencyContact() async {
    if (_AppState.emergencyContacts.isEmpty) return;
    final phone = _AppState.emergencyContacts.first['phone'];
    if (phone == null) return;
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Widget _quickAction({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    Color? bgColor,
  }) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(TSizes.cardRadiusMd),
        onTap: onTap,
        child: TRoundedCard(
          padding: const EdgeInsets.symmetric(vertical: TSizes.sm + 6),
          child: Column(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: bgColor ?? color.withValues(alpha: 0.12),
                child: Icon(icon, color: color, size: TSizes.iconMd - 2),
              ),
              const SizedBox(height: TSizes.xs + 2),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = THelperFunctions.isDarkMode(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'PyroSight Dashboard',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(dark),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Icon(
              _serverOnline ? Icons.wifi : Icons.wifi_off,
              color: _serverOnline ? Colors.greenAccent : Colors.red.shade200,
              size: 20,
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(TSizes.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Welcome header ─────────────────────────────────────
            Text(
              _displayName.isNotEmpty ? _displayName : 'Welcome back',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 14,
                  color: Colors.grey.shade500,
                ),
                const SizedBox(width: 4),
                Text(
                  'Monitoring: ${_AppState.monitoredLocation}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                ),
              ],
            ),

            const SizedBox(height: TSizes.md),

            // ── Risk Status Card ──────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [_riskColor, _riskColor.withValues(alpha: 0.75)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(TSizes.cardRadiusLg),
                boxShadow: [
                  BoxShadow(
                    color: _riskColor.withValues(alpha: 0.35),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Icon(_riskIcon, color: _riskFg, size: 52),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _riskLevel.toUpperCase(),
                          style: TextStyle(
                            color: _riskFg,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _riskMessage,
                          style: TextStyle(
                            color: _riskFg.withValues(alpha: 0.75),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _riskFg.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Fusion Score: ${(_score * 100).toStringAsFixed(0)}%',
                            style: TextStyle(color: _riskFg, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: TSizes.spaceBtwItems - 2),

            // ── Quick Actions ──────────────────────────────────────
            const TSectionHeader(title: 'Quick Actions'),
            const SizedBox(height: TSizes.sm),
            Row(
              children: [
                _quickAction(
                  icon: Icons.call,
                  label: 'Emergency\nCall',
                  color: TAppColors.emergencyIconFg,
                  bgColor: TAppColors.emergencyIconBg,
                  onTap: _callEmergencyContact,
                ),
                const SizedBox(width: TSizes.sm + 2),
                _quickAction(
                  icon: Icons.notifications_outlined,
                  label: 'View\nAlerts',
                  color: TColors.warning,
                  onTap: () =>
                      Get.find<NavigationController>().selectedIndex.value = 1,
                ),
                const SizedBox(width: TSizes.sm + 2),
                _quickAction(
                  icon: Icons.tune,
                  label: 'Control\nPanel',
                  color: TColors.info,
                  onTap: () =>
                      Get.find<NavigationController>().selectedIndex.value = 2,
                ),
              ],
            ),

            const SizedBox(height: TSizes.spaceBtwItems - 2),

            // ── Quick Stats Row ───────────────────────────────────
            TSectionHeader(
              title: 'Overview',
              trailing: Text(
                'Updated $_lastUpdated',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 11),
              ),
            ),
            const SizedBox(height: TSizes.sm),
            Row(
              children: [
                TStatTile(
                  icon: Icons.sensors,
                  label: 'Scenario',
                  value: _scenario.replaceAll('_', ' ').toUpperCase(),
                  color: TAppColors.neutralIconFg(dark),
                  iconBgColor: TAppColors.neutralIconBg(dark),
                ),
                const SizedBox(width: TSizes.sm + 2),
                TStatTile(
                  icon: Icons.local_fire_department,
                  label: 'Fire',
                  value: '$_nFire detected',
                  color: _nFire > 0
                      ? TAppColors.criticalBg(dark)
                      : TAppColors.inactiveAlertIconFg(dark),
                  iconBgColor: _nFire > 0
                      ? TAppColors.criticalBg(dark).withValues(alpha: 0.12)
                      : TAppColors.inactiveAlertIconBg(dark),
                ),
                const SizedBox(width: TSizes.sm + 2),
                TStatTile(
                  icon: Icons.cloud,
                  label: 'Smoke',
                  value: '$_nSmoke detected',
                  color: _nSmoke > 0
                      ? TAppColors.warningBg
                      : TAppColors.inactiveAlertIconFg(dark),
                  iconBgColor: _nSmoke > 0
                      ? TAppColors.warningBg.withValues(alpha: 0.12)
                      : TAppColors.inactiveAlertIconBg(dark),
                ),
                const SizedBox(width: TSizes.sm + 2),
                TStatTile(
                  icon: Icons.bolt,
                  label: 'Spark',
                  value: '$_nSpark detected',
                  color: _nSpark > 0
                      ? TAppColors.warningBg
                      : TAppColors.inactiveAlertIconFg(dark),
                  iconBgColor: _nSpark > 0
                      ? TAppColors.warningBg.withValues(alpha: 0.12)
                      : TAppColors.inactiveAlertIconBg(dark),
                ),
              ],
            ),

            const SizedBox(height: TSizes.spaceBtwItems - 2),

            // ── Weekly Summary ─────────────────────────────────────
            TSectionHeader(
              title: 'This Week',
              trailing: TextButton(
                onPressed: () =>
                    Get.find<NavigationController>().selectedIndex.value = 1,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 0),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'View all',
                  style: TextStyle(fontSize: 12, color: TColors.secondary),
                ),
              ),
            ),
            const SizedBox(height: TSizes.sm),
            Builder(
              builder: (context) {
                final summary = _weekSummary;
                return Row(
                  children: [
                    TStatTile(
                      icon: Icons.notifications_outlined,
                      label: 'Total Alerts',
                      value: '${summary.total}',
                      color: TColors.info,
                    ),
                    const SizedBox(width: TSizes.sm + 2),
                    TStatTile(
                      icon: Icons.local_fire_department,
                      label: 'Critical',
                      value: '${summary.critical}',
                      color: TColors.error,
                    ),
                    const SizedBox(width: TSizes.sm + 2),
                    TStatTile(
                      icon: Icons.warning_amber_rounded,
                      label: 'Warnings',
                      value: '${summary.warning}',
                      color: TColors.secondary,
                    ),
                  ],
                );
              },
            ),

            const SizedBox(height: TSizes.spaceBtwItems - 2),

            // ── Live Camera Feed ──────────────────────────────────
            TSectionHeader(
              title: 'Live Detection Feed',
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _serverOnline ? TColors.success : Colors.grey,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.circle, color: Colors.white, size: 8),
                    const SizedBox(width: 4),
                    Text(
                      _serverOnline ? 'LIVE' : 'OFFLINE',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: TSizes.sm),
            Container(
              width: double.infinity,
              height: 240,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(TSizes.cardRadiusLg - 2),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 10),
                ],
              ),
              clipBehavior: Clip.hardEdge,
              child: const _ExpandableCameraPreview(),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Alerts Screen
// ─────────────────────────────────────────────────────────────────────────────
class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  _AlertsScreenState createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  List<Map<String, dynamic>> _alerts = [];
  bool _loading = true;
  bool _usingCache = false;
  String _filter = 'All';
  String _search = '';

  @override
  void initState() {
    super.initState();
    // Show cached alerts immediately while fetching
    if (_AppState.cachedAlerts.isNotEmpty) {
      _alerts = List.from(_AppState.cachedAlerts);
      _loading = false;
      _usingCache = true;
    }
    _fetchAlerts();
  }

  Future<void> _fetchAlerts() async {
    setState(() => _loading = _alerts.isEmpty);
    try {
      final uid = AuthenticationRepository.instance.getUserID;
      if (uid == null) throw Exception('Not logged in');
      // Alerts are written by the Python backend (fusion_system.py) to the
      // 'Alerts' Firestore collection, tagged with the account that was
      // logged in at detection time — so each account only ever sees its
      // own history here, never another account's.
      final snapshot = await FirebaseFirestore.instance
          .collection('Alerts')
          .where('userId', isEqualTo: uid)
          .orderBy('createdAt', descending: true)
          .limit(50)
          .get()
          .timeout(const Duration(seconds: 8));
      final fetched = snapshot.docs.map((doc) => doc.data()).toList();
      _AppState.cachedAlerts = fetched;
      if (mounted) {
        setState(() {
          _alerts = fetched;
          _loading = false;
          _usingCache = false;
        });
      }
      return;
    } catch (_) {}
    // Connection failed — keep cached list
    if (mounted) {
      setState(() {
        _loading = false;
        _usingCache = _alerts.isNotEmpty;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _alerts.where((a) {
      if (_filter != 'All' && a['status'] != _filter.toLowerCase())
        return false;
      if (_search.isNotEmpty) {
        final title = (a['title'] ?? '').toString().toLowerCase();
        final time = (a['time'] ?? '').toString().toLowerCase();
        if (!title.contains(_search) && !time.contains(_search)) return false;
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Alert Notifications',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(
          THelperFunctions.isDarkMode(context),
        ),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _fetchAlerts,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          // Cached banner
          if (_usingCache)
            Container(
              width: double.infinity,
              color: TColors.secondary.withValues(alpha: 0.15),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  const Icon(
                    Icons.wifi_off,
                    size: 14,
                    color: TColors.secondary,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'Showing cached alerts — server unreachable',
                    style: TextStyle(color: TColors.secondary, fontSize: 12),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 8),

          // Search
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (v) =>
                  setState(() => _search = v.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Search alerts by title or time…',
                prefixIcon: const Icon(Icons.search, size: 20),
                isDense: true,
                filled: true,
                fillColor: Colors.grey.shade100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          const SizedBox(height: 8),

          // Filter buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final label in ['All', 'Critical', 'Warning'])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: ElevatedButton(
                    onPressed: () => setState(() => _filter = label),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _filter == label
                          ? TColors.secondary
                          : const Color(0xFFD7D7D7),
                      side: BorderSide.none,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.notifications_none,
                          size: 56,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No alerts yet.\nSwitch to Fire scenario to trigger one.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey.shade500),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _fetchAlerts,
                    child: ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final alert = filtered[index];
                        final isCritical = alert['status'] == 'critical';
                        final severityColor = isCritical
                            ? TColors.error
                            : TColors.secondary;
                        return Card(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          elevation: 3,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              TSizes.cardRadiusMd,
                            ),
                            side: BorderSide(
                              color: severityColor.withValues(alpha: 0.35),
                              width: 1,
                            ),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            leading: CircleAvatar(
                              backgroundColor: severityColor.withValues(
                                alpha: 0.12,
                              ),
                              child: Icon(
                                isCritical
                                    ? Icons.local_fire_department
                                    : Icons.warning_amber,
                                color: severityColor,
                                size: 24,
                              ),
                            ),
                            title: Text(
                              alert['title'] ?? '',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              alert['time'] ?? '',
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 12,
                              ),
                            ),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: severityColor,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${((alert['score'] ?? 0) * 100).toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            onTap: () => showDialog(
                              context: context,
                              builder: (_) => AlertDialog(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                title: Text(alert['title'] ?? ''),
                                content: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _detailRow('Time', alert['time'] ?? ''),
                                    _detailRow(
                                      'Risk Level',
                                      alert['risk_level'] ?? '',
                                    ),
                                    _detailRow(
                                      'Fusion Score',
                                      '${((alert['score'] ?? 0) * 100).toStringAsFixed(1)}%',
                                    ),
                                    _detailRow(
                                      'Severity',
                                      isCritical ? 'Critical' : 'Warning',
                                    ),
                                  ],
                                ),
                                actions: [
                                  TextButton.icon(
                                    onPressed: () => _shareAlert(alert),
                                    icon: const Icon(Icons.share, size: 16),
                                    label: const Text('Share'),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Close'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  String _alertSummary(Map<String, dynamic> alert) {
    final score = ((alert['score'] ?? 0) * 100).toStringAsFixed(1);
    return 'PyroSight Alert\n'
        '${alert['title'] ?? ''}\n'
        'Time: ${alert['time'] ?? ''}\n'
        'Risk Level: ${alert['risk_level'] ?? ''}\n'
        'Fusion Score: $score%';
  }

  Future<void> _shareAlert(Map<String, dynamic> alert) async {
    final summary = _alertSummary(alert);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.copy, color: TColors.primary),
              title: const Text('Copy alert details'),
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                await Clipboard.setData(ClipboardData(text: summary));
                if (sheetContext.mounted) Navigator.pop(sheetContext);
                messenger.showSnackBar(
                  const SnackBar(content: Text('Alert details copied')),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.sms_outlined, color: TColors.primary),
              title: const Text('Share via SMS'),
              onTap: () async {
                Navigator.pop(sheetContext);
                final uri = Uri.parse(
                  'sms:?body=${Uri.encodeComponent(summary)}',
                );
                if (await canLaunchUrl(uri)) await launchUrl(uri);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(
            '$label: ',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          Text(value, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Control Screen
// ─────────────────────────────────────────────────────────────────────────────
class ControlScreen extends StatefulWidget {
  const ControlScreen({super.key});

  @override
  _ControlScreenState createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  String _activeScenario = 'normal';
  bool _switching = false;
  Timer? _statusRefreshTimer;

  static const _scenarioInfo = {
    'normal':
        'All sensor readings are within normal range. No fire or smoke detected.',
    'early_fire':
        'Elevated temperature, gas and smoke levels. No visible flame. Medium risk.',
    'fire':
        'High temperature, gas and smoke with flame detected. High risk — alarm active.',
    'electrical':
        'Voltage and current fluctuations detected. Possible electrical fire risk.',
  };

  @override
  void initState() {
    super.initState();
    // No network call here -- HomePage (kept alive in the persistent nav
    // IndexedStack) owns the actual /current-risk polling. This just
    // re-renders periodically to pick up its latest values from _AppState,
    // so the status card below stays live while viewing this tab.
    _statusRefreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _statusRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _setScenario(String name) async {
    setState(() => _switching = true);
    try {
      await http
          .get(Uri.parse('$_kBaseUrl/set-scenario/$name'))
          .timeout(const Duration(seconds: 3));
      if (mounted) setState(() => _activeScenario = name);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not reach server')));
      }
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Widget _scenarioButton(
    String scenario,
    String label,
    IconData icon,
    Color color,
  ) {
    final isActive = _activeScenario == scenario;
    return Expanded(
      child: GestureDetector(
        onTap: _switching ? null : () => _setScenario(scenario),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isActive ? color : color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color, width: isActive ? 2 : 1),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: isActive ? Colors.white : color, size: 24),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isActive ? Colors.white : color,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = THelperFunctions.isDarkMode(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Control Panel',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(dark),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(TSizes.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Live Status ────────────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              decoration: BoxDecoration(
                color: _riskColorFor(
                  _AppState.riskLevel,
                  dark,
                ).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(TSizes.cardRadiusMd),
                border: Border.all(
                  color: _riskColorFor(
                    _AppState.riskLevel,
                    dark,
                  ).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _riskIconFor(_AppState.riskLevel),
                    color: _riskColorFor(_AppState.riskLevel, dark),
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Current Status',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        Text(
                          _AppState.riskLevel,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: _riskColorFor(_AppState.riskLevel, dark),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${(_AppState.riskScore * 100).toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: _riskColorFor(_AppState.riskLevel, dark),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: TSizes.spaceBtwItems - 2),

            // ── Scenario switcher ─────────────────────────────────
            const TSectionHeader(title: 'Sensor Scenario'),
            const SizedBox(height: TSizes.sm),
            Row(
              children: [
                _scenarioButton(
                  'normal',
                  'Normal',
                  Icons.check_circle_outline,
                  TColors.success,
                ),
                _scenarioButton(
                  'early_fire',
                  'Early\nFire',
                  Icons.thermostat,
                  TColors.warning,
                ),
                _scenarioButton(
                  'fire',
                  'Fire',
                  Icons.local_fire_department,
                  TColors.primary,
                ),
                _scenarioButton(
                  'electrical',
                  'Electrical',
                  Icons.bolt,
                  Colors.purple,
                ),
              ],
            ),

            const SizedBox(height: TSizes.sm),
            if (_switching)
              const LinearProgressIndicator()
            else
              Text(
                'Active: ${_activeScenario.replaceAll('_', ' ').toUpperCase()}',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),

            const SizedBox(height: TSizes.sm + 4),

            // ── Scenario description ──────────────────────────────
            TRoundedCard(
              padding: const EdgeInsets.all(TSizes.md - 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: Colors.blueGrey,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _scenarioInfo[_activeScenario] ??
                          'No description available.',
                      style: const TextStyle(fontSize: 13, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: TSizes.spaceBtwItems - 2),

            // ── Notifications toggle ──────────────────────────────
            const TSectionHeader(title: 'Notifications'),
            const SizedBox(height: TSizes.sm),
            Card(
              elevation: TSizes.cardElevation,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(TSizes.cardRadiusMd),
              ),
              child: SwitchListTile(
                secondary: Icon(
                  _AppState.notificationsEnabled
                      ? Icons.notifications_active
                      : Icons.notifications_off,
                  color: _AppState.notificationsEnabled
                      ? TColors.success
                      : Colors.grey,
                ),
                title: const Text(
                  'Enable Alarm Notifications',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  _AppState.notificationsEnabled
                      ? 'Alarm will ring on fire detection'
                      : 'Alarm is silenced',
                  style: const TextStyle(fontSize: 12),
                ),
                value: _AppState.notificationsEnabled,
                onChanged: (v) =>
                    setState(() => _AppState.notificationsEnabled = v),
                activeThumbColor: TColors.success,
              ),
            ),

            const SizedBox(height: TSizes.spaceBtwItems - 2),

            // ── Live camera preview ───────────────────────────────
            TSectionHeader(
              title: 'Live Camera Preview',
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _AppState.serverOnline ? TColors.success : Colors.grey,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.circle, color: Colors.white, size: 8),
                    const SizedBox(width: 4),
                    Text(
                      _AppState.serverOnline ? 'LIVE' : 'OFFLINE',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: TSizes.sm),
            Container(
              width: double.infinity,
              height: 200,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(TSizes.cardRadiusLg - 2),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 8),
                ],
              ),
              clipBehavior: Clip.hardEdge,
              child: const _ExpandableCameraPreview(),
            ),

            const SizedBox(height: TSizes.spaceBtwItems - 2),

            // ── How to test ───────────────────────────────────────
            const TSectionHeader(title: 'Quick Reference'),
            const SizedBox(height: TSizes.sm),
            TTintedInfoBox(
              icon: Icons.keyboard,
              color: TColors.info,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Laptop Keyboard Shortcuts',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: TColors.info,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final entry in const [
                    ['1', 'Normal scenario'],
                    ['2', 'Early Fire scenario'],
                    ['3', 'Fire scenario (alarm)'],
                    ['4', 'Electrical scenario'],
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: TColors.info.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              entry[0],
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(entry[1], style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Settings Screen
// ─────────────────────────────────────────────────────────────────────────────
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _displayName = '';

  @override
  void initState() {
    super.initState();
    _loadUserName();
  }

  Future<void> _loadUserName() async {
    try {
      final user = await UserRepository().fetchUserDetails();
      if (mounted && user.fullName.trim().isNotEmpty) {
        setState(() => _displayName = user.fullName.trim());
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(
          THelperFunctions.isDarkMode(context),
        ),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          // ── Profile header ─────────────────────────────────────
          TRoundedCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: TColors.primary.withValues(alpha: 0.1),
                  child: const Icon(
                    Icons.person,
                    color: TColors.primary,
                    size: 26,
                  ),
                ),
                const SizedBox(width: TSizes.sm + 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _displayName.isNotEmpty
                            ? _displayName
                            : 'PyroSight User',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'PyroSight Account',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: TSizes.spaceBtwItems - 4),

          const TSectionHeader(title: 'Account'),
          const SizedBox(height: TSizes.sm),
          _settingTile(
            context,
            icon: Icons.account_circle_outlined,
            color: Colors.indigo,
            title: 'Account',
            subtitle: 'View your profile and account details',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _AccountPage()),
            ),
          ),
          _settingTile(
            context,
            icon: Icons.contact_phone_outlined,
            color: Colors.green,
            title: 'Emergency Contacts',
            subtitle: 'Contacts to call during fire emergency',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _EmergencyContactsPage()),
            ),
          ),

          const SizedBox(height: TSizes.spaceBtwItems - 4),

          const TSectionHeader(title: 'Preferences'),
          const SizedBox(height: TSizes.sm),
          _settingTile(
            context,
            icon: Icons.notifications_outlined,
            color: Colors.blue,
            title: 'Notification Settings',
            subtitle: 'Manage alarm and alert preferences',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const _NotificationSettingsPage(),
              ),
            ),
          ),
          _settingTile(
            context,
            icon: Icons.sensors,
            color: TColors.secondary,
            title: 'Sensor Thresholds',
            subtitle: 'View detection thresholds used by the system',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _SensorThresholdsPage()),
            ),
          ),
          _settingTile(
            context,
            icon: Icons.palette_outlined,
            color: Colors.deepPurple,
            title: 'Appearance',
            subtitle: 'Choose light, dark, or system theme',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _AppearancePage()),
            ),
          ),
          _settingTile(
            context,
            icon: Icons.location_on_outlined,
            color: TColors.secondary,
            title: 'Monitored Location',
            subtitle: _AppState.monitoredLocation,
            onTap: () => _editMonitoredLocation(context),
          ),

          const SizedBox(height: TSizes.spaceBtwItems - 4),

          const TSectionHeader(title: 'About'),
          const SizedBox(height: TSizes.sm),
          _settingTile(
            context,
            icon: Icons.info_outline,
            color: Colors.teal,
            title: 'System Info',
            subtitle: 'Server connection, model and status details',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _SystemInfoPage()),
            ),
          ),
          _settingTile(
            context,
            icon: Icons.privacy_tip_outlined,
            color: Colors.brown,
            title: 'Privacy & Data',
            subtitle: 'How your alerts and account data are handled',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _PrivacyDataPage()),
            ),
          ),
          _settingTile(
            context,
            icon: Icons.directions_run,
            color: TColors.secondary,
            title: 'Evacuation Guide',
            subtitle: 'What to do when a fire is detected',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _EvacuationGuidePage()),
            ),
          ),
          _settingTile(
            context,
            icon: Icons.help_outline,
            color: Colors.purple,
            title: 'Help & Support',
            subtitle: 'How the app works and contact info',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _HelpSupportPage()),
            ),
          ),
          const SizedBox(height: 12),
          const Divider(),
          ListTile(
            leading: CircleAvatar(
              backgroundColor: TColors.secondary.withValues(alpha: 0.1),
              child: const Icon(Icons.logout, color: TColors.secondary),
            ),
            title: const Text(
              'Logout',
              style: TextStyle(
                color: TColors.secondary,
                fontWeight: FontWeight.bold,
              ),
            ),
            subtitle: const Text('Sign out of your account'),
            onTap: () async => AuthenticationRepository.instance.logout(),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  void _editMonitoredLocation(BuildContext context) {
    final ctrl = TextEditingController(text: _AppState.monitoredLocation);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Monitored Location'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Camera / room label',
            prefixIcon: Icon(Icons.location_on_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: TColors.secondary,
              side: const BorderSide(color: TColors.secondary),
            ),
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                setState(() => _AppState.monitoredLocation = ctrl.text.trim());
              }
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Widget _settingTile(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: TSizes.cardElevation,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TSizes.cardRadiusMd),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(icon, color: color, size: 22),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 14,
          color: Colors.grey,
        ),
        onTap: onTap,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Notification Settings Page
// ─────────────────────────────────────────────────────────────────────────────
class _NotificationSettingsPage extends StatefulWidget {
  const _NotificationSettingsPage();

  @override
  State<_NotificationSettingsPage> createState() =>
      _NotificationSettingsPageState();
}

class _NotificationSettingsPageState extends State<_NotificationSettingsPage> {
  bool _alarmSound = true;
  bool _popupAlert = true;
  bool _mediumRiskNotif = true;
  final AudioPlayer _testPlayer = AudioPlayer();
  bool _testPlaying = false;

  @override
  void dispose() {
    _testPlayer.dispose();
    super.dispose();
  }

  Future<void> _playTestAlarm() async {
    setState(() => _testPlaying = true);
    try {
      await _testPlayer.stop();
      await _testPlayer.setReleaseMode(ReleaseMode.stop);
      await _testPlayer.setVolume(1.0);
      await _testPlayer.play(AssetSource('alarm.wav'));
    } catch (e) {
      debugPrint('Test alarm audio error: $e');
    }
    await Future.delayed(const Duration(seconds: 3));
    if (mounted) setState(() => _testPlaying = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Notification Settings',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(
          THelperFunctions.isDarkMode(context),
        ),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionHeader('Alert Sounds'),
          _toggleTile(
            icon: Icons.volume_up,
            iconColor: TColors.primary,
            title: 'Fire Alarm Sound',
            subtitle: 'Play alarm sound when High Risk is detected',
            value: _alarmSound,
            onChanged: (v) {
              setState(() => _alarmSound = v);
              _AppState.notificationsEnabled = v;
            },
          ),
          _sectionHeader('Popup Alerts'),
          _toggleTile(
            icon: Icons.warning_amber_rounded,
            iconColor: TColors.warning,
            title: 'Fire Alert Popup',
            subtitle: 'Show popup dialog on fire detection',
            value: _popupAlert,
            onChanged: (v) => setState(() => _popupAlert = v),
          ),
          _toggleTile(
            icon: Icons.notifications_active_outlined,
            iconColor: TColors.info,
            title: 'Medium Risk Notification',
            subtitle: 'Notify when elevated risk is detected',
            value: _mediumRiskNotif,
            onChanged: (v) => setState(() => _mediumRiskNotif = v),
          ),
          _sectionHeader('Test'),
          TRoundedCard(
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: TColors.secondary.withValues(alpha: 0.12),
                  child: Icon(
                    _testPlaying ? Icons.volume_up : Icons.play_circle_fill,
                    color: TColors.secondary,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Test Alarm Sound',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        'Preview the alarm without triggering a real alert',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                ElevatedButton(
                  onPressed: _testPlaying ? null : _playTestAlarm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: TColors.secondary,
                    side: const BorderSide(color: TColors.secondary),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: Text(_testPlaying ? 'Playing…' : 'Play'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const TTintedInfoBox(
            icon: Icons.info_outline,
            color: TColors.info,
            child: Text(
              'You can also toggle the alarm from the Control screen.',
              style: TextStyle(fontSize: 12, color: TColors.info),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String text) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 4, left: 4),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: Colors.grey.shade600,
        letterSpacing: 0.8,
      ),
    ),
  );

  Widget _toggleTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Card(
      elevation: TSizes.cardElevation,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TSizes.cardRadiusMd),
      ),
      child: SwitchListTile(
        secondary: CircleAvatar(
          backgroundColor: iconColor.withValues(alpha: 0.12),
          child: Icon(icon, color: iconColor, size: 20),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        value: value,
        onChanged: onChanged,
        activeThumbColor: TColors.success,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Appearance Page (manual light/dark/system theme override)
// ─────────────────────────────────────────────────────────────────────────────
class _AppearancePage extends StatefulWidget {
  const _AppearancePage();

  @override
  State<_AppearancePage> createState() => _AppearancePageState();
}

class _AppearancePageState extends State<_AppearancePage> {
  late ThemeMode _mode = readStoredThemeMode();

  void _select(ThemeMode mode, String storageValue) {
    setState(() => _mode = mode);
    GetStorage().write(kThemeModeStorageKey, storageValue);
    Get.changeThemeMode(mode);
  }

  Widget _option(
    String title,
    String subtitle,
    IconData icon,
    ThemeMode mode,
    String storageValue,
  ) {
    final selected = _mode == mode;
    return Card(
      elevation: TSizes.cardElevation,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TSizes.cardRadiusMd),
        side: BorderSide(
          color: selected ? TColors.primary : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: TColors.primary.withValues(alpha: 0.12),
          child: Icon(icon, color: TColors.primary, size: 20),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        trailing: selected
            ? const Icon(Icons.check_circle, color: TColors.primary)
            : null,
        onTap: () => _select(mode, storageValue),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Appearance',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(
          THelperFunctions.isDarkMode(context),
        ),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _option(
            'System Default',
            'Follow your device theme setting',
            Icons.brightness_auto,
            ThemeMode.system,
            'system',
          ),
          _option(
            'Light',
            'Always use the light theme',
            Icons.light_mode,
            ThemeMode.light,
            'light',
          ),
          _option(
            'Dark',
            'Always use the dark theme',
            Icons.dark_mode,
            ThemeMode.dark,
            'dark',
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Evacuation Guide Page
// ─────────────────────────────────────────────────────────────────────────────
class _EvacuationGuidePage extends StatelessWidget {
  const _EvacuationGuidePage();

  static const _steps = [
    ['1', 'Stay calm and alert everyone in the building immediately.'],
    [
      '2',
      'Get low if there is smoke — crawl under it toward the nearest exit.',
    ],
    ['3', 'Feel doors before opening — do not open a door that is hot.'],
    ['4', 'Use stairs, never lifts/elevators, during a fire.'],
    ['5', 'Go straight to your designated meeting point outside.'],
    [
      '6',
      'Call the fire brigade once safely outside — never re-enter for belongings.',
    ],
    [
      '7',
      'Do a headcount at the meeting point and wait for emergency services.',
    ],
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Evacuation Guide',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(
          THelperFunctions.isDarkMode(context),
        ),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const TTintedInfoBox(
            icon: Icons.warning_amber_rounded,
            color: TColors.error,
            child: Text(
              'If PyroSight reports High Risk, treat it as a real fire until '
              'you have visually confirmed otherwise. Follow these steps immediately.',
              style: TextStyle(fontSize: 12, color: TColors.error, height: 1.4),
            ),
          ),
          const SizedBox(height: 16),
          TRoundedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < _steps.length; i++) ...[
                  if (i > 0) const Divider(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: TColors.primary.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          _steps[i][0],
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: TColors.primary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _steps[i][1],
                          style: const TextStyle(fontSize: 13, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// System Info Page
// ─────────────────────────────────────────────────────────────────────────────
class _SystemInfoPage extends StatelessWidget {
  const _SystemInfoPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'System Info',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(
          THelperFunctions.isDarkMode(context),
        ),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TRoundedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Connection',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 10),
                TInfoRow(
                  icon: Icons.wifi,
                  label: 'Server',
                  value: _AppState.serverOnline
                      ? 'Connected — $_kBaseUrl'
                      : 'Disconnected',
                ),
                const SizedBox(height: 6),
                TInfoRow(
                  icon: Icons.access_time,
                  label: 'Last Updated',
                  value: _AppState.lastUpdated,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TRoundedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'System',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 10),
                TInfoRow(
                  icon: Icons.notifications_active,
                  label: 'Notifications',
                  value: _AppState.notificationsEnabled
                      ? 'Enabled'
                      : 'Disabled',
                ),
                const SizedBox(height: 6),
                const TInfoRow(
                  icon: Icons.model_training,
                  label: 'Detection Model',
                  value: 'YOLOv8m + Sensor Fusion',
                ),
                const SizedBox(height: 6),
                const TInfoRow(
                  icon: Icons.info_outline,
                  label: 'App Version',
                  value: 'PyroSight v1.0',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Account Page
// ─────────────────────────────────────────────────────────────────────────────
class _AccountPage extends StatelessWidget {
  const _AccountPage();

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Account',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(
          THelperFunctions.isDarkMode(context),
        ),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      body: FutureBuilder(
        future: UserRepository().fetchUserDetails(),
        builder: (context, snapshot) {
          final name = snapshot.data?.fullName.trim() ?? '';
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: CircleAvatar(
                  radius: 36,
                  backgroundColor: TColors.primary.withValues(alpha: 0.1),
                  child: const Icon(
                    Icons.person,
                    color: TColors.primary,
                    size: 36,
                  ),
                ),
              ),
              const SizedBox(height: TSizes.spaceBtwItems - 4),
              TRoundedCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Profile',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TInfoRow(
                      icon: Icons.person_outline,
                      label: 'Name',
                      value: name.isNotEmpty ? name : 'Unknown',
                    ),
                    const SizedBox(height: 6),
                    TInfoRow(
                      icon: Icons.email_outlined,
                      label: 'Email',
                      value: user?.email ?? 'Unknown',
                    ),
                    const SizedBox(height: 6),
                    TInfoRow(
                      icon: Icons.verified_user_outlined,
                      label: 'Email Verified',
                      value: (user?.emailVerified ?? false) ? 'Yes' : 'No',
                    ),
                    const SizedBox(height: 6),
                    TInfoRow(
                      icon: Icons.badge_outlined,
                      label: 'Account ID',
                      value: user?.uid != null
                          ? '${user!.uid.substring(0, 8)}…'
                          : 'Unknown',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: TSizes.spaceBtwItems - 4),
              TRoundedCard(
                child: InkWell(
                  onTap: () async => AuthenticationRepository.instance.logout(),
                  child: const Row(
                    children: [
                      Icon(Icons.logout, color: TColors.secondary, size: 20),
                      SizedBox(width: 10),
                      Text(
                        'Logout',
                        style: TextStyle(
                          color: TColors.secondary,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Privacy & Data Page
// ─────────────────────────────────────────────────────────────────────────────
class _PrivacyDataPage extends StatelessWidget {
  const _PrivacyDataPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Privacy & Data',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(
          THelperFunctions.isDarkMode(context),
        ),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TTintedInfoBox(
            icon: Icons.lock_outline,
            color: TColors.success,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'Your data is kept private to your account',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: TColors.success,
                    fontSize: 13,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Fire and smoke alerts detected by the system are tagged to '
                  'the account signed in at the time and stored in a private, '
                  'per-account record. No other account can view your alert history.',
                  style: TextStyle(
                    fontSize: 12,
                    color: TColors.success,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: TSizes.spaceBtwItems - 4),
          TRoundedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'What we store',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 10),
                const TInfoRow(
                  icon: Icons.notifications_outlined,
                  label: 'Alert history',
                  value: 'Time, risk level, fusion score',
                ),
                const SizedBox(height: 6),
                const TInfoRow(
                  icon: Icons.email_outlined,
                  label: 'Account details',
                  value: 'Email, phone number',
                ),
                const SizedBox(height: 6),
                const TInfoRow(
                  icon: Icons.contact_phone_outlined,
                  label: 'Emergency contacts',
                  value: 'Stored on this device only',
                ),
              ],
            ),
          ),
          const SizedBox(height: TSizes.spaceBtwItems - 4),
          TRoundedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Where it lives',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Account and alert data is stored securely in Firebase '
                  'Cloud Firestore, protected by security rules that restrict '
                  'each account to its own records only.',
                  style: TextStyle(fontSize: 12, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sensor Thresholds Page
// ─────────────────────────────────────────────────────────────────────────────
class _SensorThresholdsPage extends StatelessWidget {
  const _SensorThresholdsPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Sensor Thresholds',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(
          THelperFunctions.isDarkMode(context),
        ),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const TTintedInfoBox(
            icon: Icons.info_outline,
            color: TColors.warning,
            child: Text(
              'These are the threshold values configured in the fusion detection system. '
              'When sensor readings exceed these values, the system raises an alert.',
              style: TextStyle(fontSize: 12, color: TColors.warning),
            ),
          ),
          const SizedBox(height: 16),
          const _ThresholdSection(
            title: 'Rule-Based Sensor Triggers',
            color: TColors.warning,
            icon: Icons.sensors,
            items: [
              _ThresholdItem(
                'Temperature',
                '≥ 50 °C',
                'Excessive heat indicates possible fire',
                Icons.thermostat,
              ),
              _ThresholdItem(
                'Gas Level',
                '≥ 400 ppm',
                'Elevated gas concentration',
                Icons.air,
              ),
              _ThresholdItem(
                'Smoke Density',
                '≥ 300 ppm',
                'Smoke particles detected in air',
                Icons.cloud,
              ),
              _ThresholdItem(
                'Flame Sensor',
                'Detected (1)',
                'Infrared flame signal present',
                Icons.local_fire_department,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _ThresholdSection(
            title: 'Fusion Score Risk Levels',
            color: TColors.error,
            icon: Icons.assessment,
            items: [
              _ThresholdItem(
                'High Risk (Emergency)',
                '≥ 75%',
                'Immediate danger — alarm triggered',
                Icons.warning,
              ),
              _ThresholdItem(
                'Medium Risk (Warning)',
                '≥ 40%',
                'Elevated risk — monitor closely',
                Icons.warning_amber,
              ),
              _ThresholdItem(
                'Low Risk (Safe)',
                '< 40%',
                'Environment appears normal',
                Icons.check_circle,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _ThresholdSection(
            title: 'Camera Detection',
            color: TColors.info,
            icon: Icons.videocam,
            items: [
              _ThresholdItem(
                'Fire Detection',
                'YOLOv8m model',
                'Deep learning camera model (Class 0)',
                Icons.local_fire_department,
              ),
              _ThresholdItem(
                'Smoke Detection',
                'YOLOv8m model',
                'Deep learning camera model (Class 1)',
                Icons.cloud,
              ),
            ],
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _ThresholdSection extends StatelessWidget {
  final String title;
  final Color color;
  final IconData icon;
  final List<_ThresholdItem> items;

  const _ThresholdSection({
    required this.title,
    required this.color,
    required this.icon,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: color,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 16),
            ListTile(
              dense: true,
              leading: Icon(items[i].icon, color: color, size: 20),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    items[i].sensor,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      items[i].threshold,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              subtitle: Text(
                items[i].description,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ThresholdItem {
  final String sensor;
  final String threshold;
  final String description;
  final IconData icon;
  const _ThresholdItem(
    this.sensor,
    this.threshold,
    this.description,
    this.icon,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Emergency Contacts Page
// ─────────────────────────────────────────────────────────────────────────────
class _EmergencyContactsPage extends StatefulWidget {
  const _EmergencyContactsPage();

  @override
  State<_EmergencyContactsPage> createState() => _EmergencyContactsPageState();
}

class _EmergencyContactsPageState extends State<_EmergencyContactsPage> {
  void _addContact() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Add Emergency Contact'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Contact Name',
                prefixIcon: Icon(Icons.person_outline),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                prefixIcon: Icon(Icons.phone_outlined),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: TColors.secondary,
              side: const BorderSide(color: TColors.secondary),
            ),
            onPressed: () {
              if (nameCtrl.text.isNotEmpty && phoneCtrl.text.isNotEmpty) {
                setState(() {
                  _AppState.emergencyContacts.add({
                    'name': nameCtrl.text.trim(),
                    'phone': phoneCtrl.text.trim(),
                  });
                });
                Navigator.pop(context);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _deleteContact(int index) {
    setState(() => _AppState.emergencyContacts.removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Emergency Contacts',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(
          THelperFunctions.isDarkMode(context),
        ),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add Contact',
            onPressed: _addContact,
          ),
        ],
      ),
      body: _AppState.emergencyContacts.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.contact_phone_outlined,
                    size: 56,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No emergency contacts yet.',
                    style: TextStyle(color: Colors.grey.shade500),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TColors.secondary,
                      side: const BorderSide(color: TColors.secondary),
                    ),
                    onPressed: _addContact,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Contact'),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _AppState.emergencyContacts.length,
              itemBuilder: (context, index) {
                final contact = _AppState.emergencyContacts[index];
                return Card(
                  elevation: TSizes.cardElevation,
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(TSizes.cardRadiusMd),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: TColors.primary.withValues(alpha: 0.1),
                      child: const Icon(Icons.person, color: TColors.primary),
                    ),
                    title: Text(
                      contact['name'] ?? '',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      contact['phone'] ?? '',
                      style: const TextStyle(fontSize: 13),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.call, color: TColors.success),
                          tooltip: 'Call',
                          onPressed: () async {
                            final uri = Uri.parse('tel:${contact['phone']}');
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(uri);
                            }
                          },
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: TColors.error,
                          ),
                          tooltip: 'Delete',
                          onPressed: () => _deleteContact(index),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: _AppState.emergencyContacts.isNotEmpty
          ? FloatingActionButton(
              onPressed: _addContact,
              backgroundColor: TColors.secondary,
              child: const Icon(Icons.add),
            )
          : null,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Help & Support Page
// ─────────────────────────────────────────────────────────────────────────────
class _HelpSupportPage extends StatelessWidget {
  const _HelpSupportPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Help & Support',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: TAppColors.headerBg(
          THelperFunctions.isDarkMode(context),
        ),
        foregroundColor: TColors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // App overview
          _helpCard(
            icon: Icons.info_outline,
            color: Colors.blue,
            title: 'About PyroSight',
            content:
                'PyroSight is an AI-powered fire safety monitoring system. '
                'It combines a YOLOv8m camera detection model with a multi-sensor fusion pipeline '
                'to detect fire and smoke in real time, and alerts you instantly on your mobile phone.',
          ),

          _helpCard(
            icon: Icons.videocam_outlined,
            color: TColors.secondary,
            title: 'How the Camera Detection Works',
            content:
                'A laptop webcam streams live video to the detection model (YOLOv8m). '
                'The model identifies fire (Class 0) and smoke (Class 1) in each frame. '
                'Detected objects are highlighted with bounding boxes on the live feed shown in the app.',
          ),

          _helpCard(
            icon: Icons.sensors,
            color: Colors.green,
            title: 'How the Sensor Fusion Works',
            content:
                'Virtual sensor readings (temperature, gas, smoke, flame) are fed into '
                'a trained ML pipeline (XGBoost + LightGBM + CatBoost). '
                'The fusion score combines the sensor prediction (50%) and camera detection (50%) '
                'to determine the final risk level.',
          ),

          _helpCard(
            icon: Icons.bar_chart,
            color: Colors.purple,
            title: 'Risk Levels Explained',
            content:
                '🔴 High Risk (≥ 75%) — Fire confirmed. Alarm triggered on laptop and phone.\n\n'
                '🟠 Medium Risk (≥ 40%) — Elevated sensors or early smoke. Stay alert.\n\n'
                '🟢 Low Risk (< 40%) — Environment is safe. No action needed.',
          ),

          _helpCard(
            icon: Icons.phone_android,
            color: Colors.teal,
            title: 'Using the App',
            content:
                '1. Make sure your laptop runs fusion_system.py.\n'
                '2. Connect your phone to the same WiFi/hotspot as the laptop.\n'
                '3. Open the app — the live camera feed and risk level update automatically.\n'
                '4. Use the Control screen to switch scenarios or toggle alarm notifications.\n'
                '5. The Alerts screen shows a history of all detected events.',
          ),

          // Contact support
          Card(
            elevation: 3,
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: TColors.primary.withValues(alpha: 0.1),
                        child: const Icon(
                          Icons.mail_outline,
                          color: TColors.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Contact Support',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'For questions, feedback, or issues with the app:',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () async {
                      final uri = Uri.parse(
                        'mailto:hafsahmirza064@gmail.com'
                        '?subject=PyroSight%20Support',
                      );
                      if (await canLaunchUrl(uri)) await launchUrl(uri);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: TColors.primary.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: TColors.primary.withValues(alpha: 0.3),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.email, color: TColors.primary, size: 18),
                          SizedBox(width: 8),
                          Text(
                            'hafsahmirza064@gmail.com',
                            style: TextStyle(
                              color: TColors.primary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),
          Center(
            child: Text(
              'PyroSight v1.0 — FYP Project',
              style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _helpCard({
    required IconData icon,
    required Color color,
    required String title,
    required String content,
  }) {
    return Card(
      elevation: 3,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(content, style: const TextStyle(fontSize: 13, height: 1.5)),
          ],
        ),
      ),
    );
  }
}
