import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/config/app_config.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/event_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/social_repository.dart';
import 'data/repositories/saved_events_repository.dart';
import 'data/repositories/discovery_preferences_repository.dart';
import 'data/repositories/ticket_repository.dart';
import 'data/repositories/payment_repository.dart';
import 'data/repositories/wallet_repository.dart';
import 'data/repositories/ride_repository.dart';
import 'data/repositories/attendance_group_repository.dart';
import 'data/repositories/notification_repository.dart';
import 'data/repositories/organizer_repository.dart';
import 'data/repositories/venue_commerce_repository.dart';
import 'data/repositories/admin_repository.dart';
import 'logic/blocs/event/event_bloc.dart';
import 'data/services/realtime_service.dart';
import 'data/services/fcm_service.dart';
import 'data/services/offline_store.dart';
import 'data/services/connectivity_service.dart';
import 'presentation/widgets/connectivity_banner.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ── System UI ──────────────────────────────────────────────────────────────
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.white,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  try {
    AppConfig.validate();
  } on StateError {
    runApp(const _ConfigurationErrorApp());
    return;
  }
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseAnonKey,
    authOptions:
        const FlutterAuthClientOptions(authFlowType: AuthFlowType.pkce),
  );

  // ── Repositories ──────────────────────────────────────────────────────────
  final offlineStore = createOfflineStore();
  final connectivityService = ConnectivityService(
    healthUri: Uri.parse(AppConfig.supabaseUrl + '/rest/v1/'),
  )..start();
  final eventRepository = EventRepository(offlineStore: offlineStore);
  final authRepository = AuthRepository(offlineStore: offlineStore);
  await authRepository.initialize();
  final fcmService = FCMService();
  // Notifications are enhancement-only; never block the first Flutter frame.
  unawaited(fcmService.initialize());
  var syncedFcmUserId = authRepository.user?.id;
  authRepository.addListener(() {
    final userId = authRepository.user?.id;
    if (userId == null) {
      syncedFcmUserId = null;
    } else if (userId != syncedFcmUserId) {
      syncedFcmUserId = userId;
      unawaited(fcmService.syncCurrentTokenToSupabase());
    }
  });
  final socialRepository = SocialRepository();
  final savedEventsRepository =
      SavedEventsRepository(authRepository: authRepository);
  final ticketRepository = TicketRepository(
    authRepository: authRepository,
    offlineStore: offlineStore,
    connectivity: connectivityService,
  );
  final paymentRepository =
      PaymentRepository(connectivity: connectivityService);
  final rideRepository = RideRepository();
  final groupRepository = AttendanceGroupRepository();
  final venueCommerceRepository = VenueCommerceRepository();
  final walletRepository = WalletRepository(
    authRepository: authRepository,
    ticketRepository: ticketRepository,
    paymentRepository: paymentRepository,
    rideRepository: rideRepository,
    venueCommerceRepository: venueCommerceRepository,
  );
  final notificationRepository =
      NotificationRepository(offlineStore: offlineStore);
  final organizerRepository =
      OrganizerRepository(authRepository: authRepository);
  final adminRepository = AdminRepository();

  if (authRepository.isSignedIn) {
    // These enrichments are non-critical. Home can render from cache or
    // anonymous event data immediately while they refresh in the background.
    unawaited(savedEventsRepository.load());
    unawaited(notificationRepository.fetchNotifications());
  }

  // Centralized Supabase Realtime Service
  RealtimeService(
    authRepository: authRepository,
    savedEventsRepository: savedEventsRepository,
    socialRepository: socialRepository,
    ticketRepository: ticketRepository,
    notificationRepository: notificationRepository,
  );

  final discoveryPreferences = await DiscoveryPreferencesRepository.create();
  final preferences = await SharedPreferences.getInstance();
  final showOnboarding =
      !(preferences.getBool(DiscoveryPreferencesRepository.completionKey) ??
          false);

  runApp(FutureTimesApp(
    eventRepository: eventRepository,
    authRepository: authRepository,
    socialRepository: socialRepository,
    showOnboarding: showOnboarding,
    savedEventsRepository: savedEventsRepository,
    discoveryPreferences: discoveryPreferences,
    notificationRepository: notificationRepository,
    organizerRepository: organizerRepository,
    ticketRepository: ticketRepository,
    walletRepository: walletRepository,
    connectivityService: connectivityService,
    rideRepository: rideRepository,
    groupRepository: groupRepository,
    venueCommerceRepository: venueCommerceRepository,
    paymentRepository: paymentRepository,
    adminRepository: adminRepository,
  ));
}

class _ConfigurationErrorApp extends StatelessWidget {
  const _ConfigurationErrorApp();

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Future Times Events',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    children: [
                      const Icon(Icons.settings_outlined,
                          size: 64, color: AppTheme.electricIndigo),
                      const SizedBox(height: 20),
                      Text('Local configuration needed',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 12),
                      const Text(
                        'Your local Supabase values were not passed to Flutter. '
                        'Start Chrome with tools/run_chrome.ps1 or Android with '
                        'tools/run_android.ps1. Both safely read '
                        'config/app_config.local.json. Never use a '
                        'service-role key in Flutter.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class FutureTimesApp extends StatefulWidget {
  const FutureTimesApp({
    super.key,
    required this.eventRepository,
    required this.authRepository,
    required this.socialRepository,
    required this.showOnboarding,
    required this.savedEventsRepository,
    required this.discoveryPreferences,
    required this.notificationRepository,
    required this.organizerRepository,
    required this.ticketRepository,
    required this.walletRepository,
    required this.connectivityService,
    required this.rideRepository,
    required this.groupRepository,
    required this.venueCommerceRepository,
    required this.paymentRepository,
    required this.adminRepository,
  });

  final EventRepository eventRepository;
  final AuthRepository authRepository;
  final SocialRepository socialRepository;
  final bool showOnboarding;
  final SavedEventsRepository savedEventsRepository;
  final DiscoveryPreferencesRepository discoveryPreferences;
  final NotificationRepository notificationRepository;
  final OrganizerRepository organizerRepository;
  final TicketRepository ticketRepository;
  final WalletRepository walletRepository;
  final ConnectivityService connectivityService;
  final RideRepository rideRepository;
  final AttendanceGroupRepository groupRepository;
  final VenueCommerceRepository venueCommerceRepository;
  final PaymentRepository paymentRepository;
  final AdminRepository adminRepository;

  @override
  State<FutureTimesApp> createState() => _FutureTimesAppState();
}

class _FutureTimesAppState extends State<FutureTimesApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _router = buildAppRouter(
      eventRepository: widget.eventRepository,
      authRepository: widget.authRepository,
      socialRepository: widget.socialRepository,
      showOnboarding: widget.showOnboarding,
      savedEventsRepository: widget.savedEventsRepository,
      discoveryPreferences: widget.discoveryPreferences,
      notificationRepository: widget.notificationRepository,
      organizerRepository: widget.organizerRepository,
      ticketRepository: widget.ticketRepository,
      walletRepository: widget.walletRepository,
      rideRepository: widget.rideRepository,
      groupRepository: widget.groupRepository,
      venueCommerceRepository: widget.venueCommerceRepository,
      paymentRepository: widget.paymentRepository,
      adminRepository: widget.adminRepository,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => EventBloc(repository: widget.eventRepository),
      child: MaterialApp.router(
        builder: (context, child) => Column(
          children: [
            ConnectivityBanner(service: widget.connectivityService),
            Expanded(child: child ?? const SizedBox.shrink()),
          ],
        ),
        title: 'Future Times Events',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        routerConfig: _router,
      ),
    );
  }

  @override
  void dispose() {
    widget.connectivityService.dispose();
    super.dispose();
  }
}
