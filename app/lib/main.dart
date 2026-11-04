import 'dart:convert';

import 'package:app/app_config.dart';
import 'package:app/providers/cart_provider.dart';
import 'package:app/services/object_profile_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'bloc/object_profile/object_profile_event.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'routes/app_routes.dart';
import 'core/theme.dart';
import 'providers/nav_provider.dart';
import 'providers/auth_provider.dart';
import 'bloc/object_profile/object_profile_bloc.dart';
import 'bloc/object_profile_my_list/object_profile_my_list_bloc.dart';
import 'bloc/object_profile_my_list/object_profile_my_list_event.dart';

import 'firebase_options.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialisation FlutterFire
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
    alert: true,
    badge: true,
    sound: true,
  );

  // Écouter les notifications en premier plan
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    print('--- NOTIFICATION REÇUE EN PREMIER PLAN ---');
    print('Titre : ${message.notification?.title}');
    print('Corps : ${message.notification?.body}');
  });

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  // Initialisation Stripe
  Stripe.publishableKey = "pk_live_51TUCKxC9bnvlKMDcxWFcmDuo0FfvsekqWLcXjiubsL3RbYaDdU6jB1DdImjzbdontIGd97u7ZJY1J0ZcHZR1Sr6Y00XnD4EgvB";

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => NavProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => CartProvider()),
      ],
      child: const RootApp(),
    ),
  );
}

class RootApp extends StatefulWidget {
  const RootApp({super.key});

  @override
  State<RootApp> createState() => _RootAppState();
}

class _RootAppState extends State<RootApp> {
  int? _lastRegisteredPersonId;

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final token = authProvider.accessToken;
    final personIdStr = authProvider.userId;

    if (token == null || token.isEmpty || personIdStr == null) {
      _lastRegisteredPersonId = null; // Réinitialisation si déconnexion
      return MaterialApp(
        navigatorKey: navigatorKey,
        title: 'Jackpot App',
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: appTheme,
        routes: appRoutes,
        initialRoute: '/',
      );
    }

    final personId = int.parse(personIdStr);

    // Si un utilisateur est connecté et que le token n'a pas encore été envoyé pour cet ID
    if (_lastRegisteredPersonId != personId) {
      _lastRegisteredPersonId = personId;
      initAndSendNotificationToken(personId);
    }

    return MultiBlocProvider(
      providers: [
        BlocProvider<ObjectProfileBloc>(
          create: (_) => ObjectProfileBloc(
            service: ObjectProfileService(),
            token: token,
            personId: personId,
          )..add(LoadProfiles()),
        ),
        BlocProvider<ObjectProfileMyListBloc>(
          create: (_) => ObjectProfileMyListBloc(
            service: ObjectProfileService(),
            token: token,
            personId: personId,
          )..add(LoadProfilesMyList()),
        ),
      ],
      child: MaterialApp(
        title: 'Jackpot App',
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: appTheme,
        routes: appRoutes,
        initialRoute: '/',
      ),
    );
  }
}

/// Initialise la permission, récupère le token FCM et l'envoie au backend avec le personId
Future<void> initAndSendNotificationToken(int personId) async {
  try {
    NotificationSettings settings = await FirebaseMessaging.instance.requestPermission();
    print('--- PERMISSION STATUS : ${settings.authorizationStatus} ---');

    String? token = await FirebaseMessaging.instance.getToken();
    print('--- TOKEN OBTENU : $token POUR PERSON_ID : $personId ---');

    if (token != null) {
      await sendTokenToApi(token, personId);
    }
  } catch (e) {
    print('--- ERREUR INITIALISATION NOTIFICATION : $e ---');
  }
}

Future<void> sendTokenToApi(String token, int personId) async {
  final url = AppConfig.notificationEndpoint;

  try {
    final response = await http.post(
      Uri.parse(url),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'fcmToken': token,
        'id_person': personId,
      }),
    );

    print('--- REPONSE SERVEUR : ${response.statusCode} - ${response.body} ---');
  } catch (e) {
    print('--- ERREUR RESEAU : $e ---');
  }
}