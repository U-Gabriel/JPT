import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;

import 'package:app/app_config.dart';

import '../services/api_client.dart';

class AuthProvider extends ChangeNotifier {
  bool _isAuthenticated = false;
  String? _accessToken;
  String? _userId;

  Map<String, dynamic>? _userData;


  bool get isAuthenticated => _isAuthenticated;
  String? get userId => _userId;
  String? get accessToken => _accessToken;

  Map<String, dynamic>? get userData => _userData;

  Map<String, dynamic>? _user;

  Map<String, dynamic>? get user => _user;

  bool get isLoggedIn => _isAuthenticated;

  AuthProvider() {
    _loadUser();

    ApiClient().onForceLogout = () {
      _isAuthenticated = false;
      _accessToken = null;
      _userId = null;
      _userData = null;
      _user = null;
      _pseudo = null;
      notifyListeners();
    };
  }

  Future<void> _loadUser() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    final userId = prefs.getString('id_person');
    final userDataJson = prefs.getString('data');


    if (token != null && userId != null && userDataJson != null) {
      _isAuthenticated = true;
      _accessToken = token;
      _userId = userId;
      _userData = jsonDecode(userDataJson);
      notifyListeners();
      _pseudo = _userData?['pseudo'];
      _user = _userData;
      _isAuthenticated = true;
    } else {
      _isAuthenticated = false;
      _user = null;
    }
  }

  String? _pseudo;
  String? get pseudo => _pseudo;

  Future<bool> login(String pseudo, String password) async {
    final url = Uri.parse(AppConfig.loginEndpoint);
    print("➡️ Tentative login vers $url avec pseudo=$pseudo");

    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'pseudo': pseudo, 'password': password}),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final json = jsonDecode(response.body);
        final data = json['data'];

        _accessToken = data['token'];
        final String refreshToken = data['refresh_token']; // Récupération du refresh
        _userId = data['id_person'].toString();
        _pseudo = data['pseudo'];
        _userData = data;
        _isAuthenticated = true;

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('token', _accessToken!);
        await prefs.setString('refresh_token', refreshToken); // Stockage local
        await prefs.setString('id_person', _userId!);
        await prefs.setString('data', jsonEncode(_userData));

        notifyListeners();
        return true;
      } else {
        return false;
      }
    } catch (e) {
      return false;
    }
  }

  Future<Map<String, dynamic>> validateAccount({
    required String pseudo,
    required String mail,
    required String password,
    required String code,
  }) async {
    final url = Uri.parse(AppConfig.validateAccountEndpoint);
    try {
      final response = await http
          .patch(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          "pseudo": pseudo,
          "mail": mail,
          "password": password,
          "code": code,
        }),
      )
          .timeout(const Duration(seconds: 15));

      debugPrint("➡️ validateAccount status=${response.statusCode}");
      debugPrint("➡️ validateAccount body=${response.body}");

      final dynamic decoded = jsonDecode(response.body);
      final Map<String, dynamic> body =
      decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};

      final bool isHttpOk = response.statusCode == 200 || response.statusCode == 201;
      final bool isApiOk = body['status']?.toString().toUpperCase() == "OK";

      if (!isHttpOk || !isApiOk) {
        final String message = body['message']?.toString().trim().isNotEmpty == true
            ? body['message'].toString()
            : "Code incorrect ou expiré.";
        return {"success": false, "message": message};
      }

      final dynamic rawData = body['data'];
      final Map<String, dynamic> data =
      rawData is Map<String, dynamic> ? rawData : <String, dynamic>{};
      final Map<String, dynamic> userData = data['user'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(data['user'] as Map<String, dynamic>)
          : Map<String, dynamic>.from(data);

      // Supporte les deux formats de réponse (token/refresh_token dans user ou dans data).
      String? token = _extractNonEmptyString(userData['token'] ?? data['token']);
      String? refreshToken = _extractNonEmptyString(
        userData['refresh_token'] ??
            userData['refreshToken'] ??
            data['refresh_token'] ??
            data['refreshToken'],
      );

      // Repli propre sur login() si un token manque (évite une session incomplète ou un logout forcé).
      if (token == null || refreshToken == null) {
        final bool loggedIn = await login(pseudo, password);
        if (loggedIn) {
          return {"success": true, "message": "Compte validé et connecté !"};
        }
        return {
          "success": false,
          "message": "Compte validé, mais connexion automatique impossible.",
        };
      }

      final String resolvedId =
          _extractNonEmptyString(userData['id_person'] ?? data['id_person']) ?? '';
      final String resolvedPseudo =
          _extractNonEmptyString(userData['pseudo'] ?? data['pseudo']) ?? pseudo;

      userData['id_person'] = resolvedId;
      userData['pseudo'] = resolvedPseudo;
      userData['token'] = token;
      userData['refresh_token'] = refreshToken;

      _accessToken = token;
      _userId = resolvedId.isNotEmpty ? resolvedId : null;
      _pseudo = resolvedPseudo;
      _userData = userData;
      _user = userData;
      _isAuthenticated = true;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('token', token);
      await prefs.setString('refresh_token', refreshToken);
      if (resolvedId.isNotEmpty) {
        await prefs.setString('id_person', resolvedId);
      }
      await prefs.setString('data', jsonEncode(userData));

      notifyListeners();
      return {"success": true, "message": "Compte validé et connecté !"};
    } on FormatException {
      return {"success": false, "message": "Réponse serveur invalide."};
    } catch (e) {
      debugPrint("💥 Erreur validateAccount : $e");
      return {"success": false, "message": "Erreur technique : $e"};
    }
  }

  String? _extractNonEmptyString(dynamic value) {
    if (value == null) return null;
    if (value is Map || value is List || value is bool) return null;
    final String str = value.toString().trim();
    return str.isEmpty ? null : str;
  }


  Future<void> logout() async {
    _isAuthenticated = false;
    _accessToken = null;
    _userId = null;
    _userData = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();

    notifyListeners();
  }


  Future<bool> signup({
    required String email,
    required String pseudo,
    required String password,
    required String firstname,
    String? surname,
    String? numberPhone,
  }) async {
    final url = Uri.parse(AppConfig.signupEndpoint);

    final response = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'mail': email,
        'pseudo': pseudo,
        'password': password,
        'firstname': firstname,
        'surname': surname ?? '',
        'number_phone': numberPhone ?? '',
      }),
    );

    print("Signup status: ${response.statusCode}");
    print("Response: ${response.body}");

    if (response.statusCode == 201 || response.statusCode == 200) {
      /*final json = jsonDecode(response.body);
      final data = json['data'];

      _isAuthenticated = true;
      _userId = data['id_person'].toString();
      _firstName = data['firstname'];
      _accessToken = data['token'];
      _userData = data;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('id_person', _userId!);
      await prefs.setString('firstName', _firstName!);
      await prefs.setString('token', _accessToken!);
      await prefs.setString('data', jsonEncode(_userData));

      notifyListeners();*/
      return true;
    } else {
      return false;
    }
  }

  Future<bool> sendValidationMail(String email) async {
    final url = Uri.parse(AppConfig.sendMailEndpoint);
    try {
      print("➡️ Envoi mail à : $url pour $email"); // Debug
      final response = await http.patch(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({"mail": email}),
      ).timeout(const Duration(seconds: 10));


      // Vérifie si le status est 200 OU si le JSON contient "OK"
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return data['status'] == "OK";
      }
      return false;
    } catch (e) {
      print("💥 Erreur lors de l'appel sendMail: $e");
      return false;
    }
  }

  Future<bool> requestPasswordReset(String email) async {
    final url = Uri.parse(AppConfig.requestForgotPasswordResetEndpoint);

    try {

      final response = await http.patch(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'mail': email}),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final Map<String, dynamic> json = jsonDecode(response.body);

        return json['status'] == "OK";
      }
      return false;
    } catch (e) {
      debugPrint("💥 Erreur Exception requête reset : $e");
      return false;
    }
  }


  Future<bool> verifyResetCode(String email, String code) async {
    final url = Uri.parse(AppConfig.requestConfimationSimpleForgotPasswordResetEndpoint);

    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'mail': email,
          'code': code,
        }),
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        // On vérifie si l'API renvoie status OK et valid true
        return json['status'] == "OK" && json['data']['valid'] == true;
      }
      return false;
    } catch (e) {
      debugPrint("Erreur vérification code : $e");
      return false;
    }
  }

  Future<bool> finalizePasswordReset({
    required String email,
    required String code,
    required String newPassword
  }) async {
    final url = Uri.parse(AppConfig.requestModificationPasswordResetEndpoint);
    try {
      final response = await http.patch(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'mail': email,
          'code': code,
          'password': newPassword,
        }),
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        return json['status'] == "OK";
      }
      return false;
    } catch (e) {
      debugPrint("Erreur modification mot de passe : $e");
      return false;
    }
  }

  ///




  Future<bool> sendResetCodeByEmail(String email, String code) async {
    final url = Uri.parse(AppConfig.requestPasswordResetEndpoint);

    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'verificationCode': code}),
      );

      return response.statusCode == 200;
    } catch (e) {
      debugPrint("Erreur envoi mail : $e");
      return false;
    }
  }

  /// Just test for the moment
  Future<bool> resetPassword(String email, String newPassword) async {
    final url = Uri.parse(AppConfig.resetPasswordEndpoint);

    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': newPassword}),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint("Erreur reset password : $e");
      return false;
    }
  }



}
