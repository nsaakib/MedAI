import 'localization.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design.dart';
import 'models.dart';
import 'motion.dart';
import 'screens/auth_live.dart';
import 'screens/workspace.dart';
import 'screens/private_profile.dart';
import 'screens/documents_live.dart';
import 'screens/medicines_live.dart';
import 'screens/doctors_live.dart';
import 'services/doctors_directory.dart';
import 'screens/care_live.dart';
import 'screens/sos_live.dart';
import 'screens/ai_studio.dart';
import 'screens/health_dashboard.dart';
import 'screens/health_live.dart';
import 'screens/knowledge_live.dart';
import 'screens/purchase_flow.dart';
import 'screens/blood_live.dart';
import 'services/blood.dart';
import 'services/reminders.dart' show notificationTaps;
import 'screens/pharmacies_live.dart';
import 'screens/extraction_live.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BloodPush.start();
  final state = AppState();
  runApp(MedBootstrap(state: state));
}

class MedBootstrap extends StatefulWidget {
  const MedBootstrap({super.key, required this.state});
  final AppState state;
  @override
  State<MedBootstrap> createState() => _MedBootstrapState();
}

class _MedBootstrapState extends State<MedBootstrap> {
  late final Future<void> initialization;
  @override
  void initState() {
    super.initState();
    initialization = widget.state.initialize();
    // A tapped blood alert opens that request.
    notificationTaps.stream.listen((payload) {
      if (!payload.startsWith(bloodPayloadPrefix)) return;
      final id = payload.substring(bloodPayloadPrefix.length);
      initialization.then((_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          appNavigator.currentState?.pushNamed('/blood-request', arguments: id);
        });
      });
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: initialization,
    builder: (_, snapshot) {
      if (snapshot.connectionState == ConnectionState.done) {
        return MedAiApp(state: widget.state);
      }
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Inter'),
        home: const MedLaunchScreen(),
      );
    },
  );
}

/// Lets a tapped notification open its screen from outside the widget tree.
final appNavigator = GlobalKey<NavigatorState>();

class MedAiApp extends StatelessWidget {
  const MedAiApp({super.key, required this.state});
  final AppState state;
  @override
  Widget build(BuildContext c) => Scope(
    state: state,
    child: ValueListenableBuilder<Locale>(
      valueListenable: UiLanguage.locale,
      builder: (context, locale, _) => MaterialApp(
        builder: (context, child) => ValueListenableBuilder<double>(
          valueListenable: UiLanguage.textSize,
          builder: (context, size, _) {
            final media = MediaQuery.of(context);
            final phone = media.textScaler.scale(10) / 10;
            // The app's size is a floor, not a multiplier: a phone already set
            // to large text is not made larger still, so screens keep fitting.
            return MediaQuery(
              data: media.copyWith(
                textScaler: TextScaler.linear(
                  (phone > size ? phone : size).clamp(1.0, 2.0),
                ),
              ),
              child: child!,
            );
          },
        ),
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('bn')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        title: 'Med.ai',
        navigatorKey: appNavigator,
        debugShowCheckedModeBanner: false,
        initialRoute:
            isSosRoute(
              WidgetsBinding.instance.platformDispatcher.defaultRouteName,
            )
            ? '/ambulance-sos'
            : (state.signedIn ? '/home' : '/welcome'),
        theme: ThemeData(
          useMaterial3: true,
          pageTransitionsTheme: const PageTransitionsTheme(
            builders: {
              TargetPlatform.android: MedPageTransitions(),
              TargetPlatform.iOS: MedCupertinoTransitions(),
              TargetPlatform.macOS: MedCupertinoTransitions(),
              TargetPlatform.windows: MedPageTransitions(),
              TargetPlatform.linux: MedPageTransitions(),
              TargetPlatform.fuchsia: MedPageTransitions(),
            },
          ),
          fontFamily: locale.languageCode == 'bn' ? 'NotoSansBengali' : 'Inter',
          scaffoldBackgroundColor: Colors.white,
          colorScheme: ColorScheme.fromSeed(
            seedColor: blue,
            primary: blue,
            secondary: purple,
            surface: Colors.white,
          ),
          textTheme: const TextTheme(
            bodyMedium: TextStyle(color: navy, fontSize: 15),
            bodyLarge: TextStyle(color: navy, fontSize: 16),
            titleMedium: TextStyle(color: navy, fontSize: 17),
            labelLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 52),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(26),
              ),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 48),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          switchTheme: const SwitchThemeData(
            materialTapTargetSize: MaterialTapTargetSize.padded,
          ),
          inputDecorationTheme: InputDecorationTheme(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            filled: true,
            fillColor: const Color(0xFFF5F8FF),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(
                color: Color(0xFFCFDBFF),
                width: 1.5,
              ),
            ),
            labelStyle: const TextStyle(color: ink2, fontSize: 15),
          ),
        ),
        onGenerateRoute: (settings) {
          final Widget page = switch (isSosRoute(settings.name)
              ? '/ambulance-sos'
              : settings.name) {
            '/welcome' => const AuthLive(mode: 'welcome'),
            '/login' => const AuthLive(mode: 'login'),
            '/register' => const AuthLive(mode: 'register'),
            '/home' => const HomeLive(),
            '/knowledge' => const KnowledgeLive(),
            '/add' ||
            '/camera' ||
            '/review' ||
            '/analyzing' ||
            '/extraction' => const DocumentsLive(),
            '/medicine' => MedicineLive(
              id: settings.arguments is String
                  ? settings.arguments as String
                  : null,
              initial: settings.arguments is Map
                  ? Map<String, dynamic>.from(settings.arguments as Map)
                  : null,
            ),
            '/ocr-review' => ExtractionLive(
              documentId: settings.arguments as String,
            ),
            '/today' => const MedicineListLive(),
            '/prices' => const PurchaseFlowLive(step: PurchaseStep.prices),
            '/total-cost' => const PurchaseFlowLive(step: PurchaseStep.total),
            '/budget' => const PurchaseFlowLive(step: PurchaseStep.budget),
            '/budget-result' => const PurchaseFlowLive(
              step: PurchaseStep.result,
            ),
            '/quantities' => const PurchaseFlowLive(
              step: PurchaseStep.quantities,
            ),
            '/basket' => PurchaseFlowLive(
              step: PurchaseStep.basket,
              only: settings.arguments is List
                  ? {for (final id in settings.arguments as List) '$id'}
                  : null,
            ),
            '/reminders' => const RemindersLive(),
            '/blood' => const BloodHubLive(),
            '/blood-new' => const BloodRequestForm(),
            '/blood-request' => BloodRequestDetail(
              id: settings.arguments as String,
            ),
            '/records' ||
            '/history' => RecordsLive(history: settings.name == '/history'),
            '/ai-studio' => AiStudio(statistics: settings.arguments == true),
            '/health-dashboard' => const HealthDashboard(),
            '/health' || '/heart' => const HealthLive(),
            '/private-profile' => const PrivateProfile(),
            '/profile' || '/settings' => const ProfileLive(),
            '/pharmacies' => const PharmaciesLive(),
            '/doctors' => DoctorsLive(
              initialDivision: settings.arguments is Map
                  ? (settings.arguments as Map)['division'] as String?
                  : null,
              initialSpecialty: settings.arguments is Map
                  ? (settings.arguments as Map)['specialty'] as String?
                  : null,
            ),
            '/doctor-profile' =>
              settings.arguments is DoctorListing
                  ? DoctorProfileLive(
                      doctor: settings.arguments as DoctorListing,
                    )
                  : const DoctorsLive(),
            '/doctor-appointment' =>
              settings.arguments is DoctorListing
                  ? DoctorAppointmentLive(
                      doctor: settings.arguments as DoctorListing,
                    )
                  : const DoctorsLive(),
            '/ambulance-sos' => const EmergencySosLive(),
            '/care' => const CareLive(),
            '/handoff' || '/match' => const ReviewRequestLive(),
            '/cases' => const CasesLive(),
            _ => const ServiceStatusLive(),
          };
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (context) => AnimatedBuilder(
              animation: state,
              builder: (c, _) => AnnotatedRegion<SystemUiOverlayStyle>(
                value:
                    const [
                      '/welcome',
                      '/login',
                      '/register',
                    ].contains(settings.name)
                    ? SystemUiOverlayStyle.light.copyWith(
                        statusBarColor: Colors.transparent,
                        systemNavigationBarColor: const Color(0xFF001631),
                        systemNavigationBarIconBrightness: Brightness.light,
                      )
                    : SystemUiOverlayStyle.dark.copyWith(
                        statusBarColor: Colors.transparent,
                        systemNavigationBarColor: Colors.white,
                        systemNavigationBarIconBrightness: Brightness.dark,
                      ),
                child:
                    // The ambulance screen keeps 999 reachable when signed out.
                    !isSosRoute(settings.name) &&
                        (!state.signedIn || state.needsSignIn) &&
                        !const [
                          '/welcome',
                          '/login',
                          '/register',
                        ].contains(settings.name)
                    ? const AuthLive(mode: 'login')
                    : page,
              ),
            ),
          );
        },
      ),
    ),
  );
}
