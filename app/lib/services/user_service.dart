import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:app/app_config.dart';

import 'api_client.dart';

class DeleteAccountResult {
  final bool success;
  final bool hasObjectProfiles;
  final int objectProfileCount;
  final String message;

  const DeleteAccountResult({
    required this.success,
    this.hasObjectProfiles = false,
    this.objectProfileCount = 0,
    required this.message,
  });
}

class UserService {
  final ApiClient _apiClient = ApiClient();
  Future<Map<String, dynamic>?> fetchMyProfile() async {
    final url = Uri.parse(AppConfig.profileEndpoint);

    try {
      final response = await _apiClient.get(url);

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded['status'] == "OK") {
          return decoded['data'];
        }
      }
      return null;
    } catch (e) {
      print("💥 Erreur UserService (me) : $e");
      return null;
    }
  }

  Future<DeleteAccountResult> deleteMyAccount() async {
    final url = Uri.parse(AppConfig.deleteProfileEndpoint);

    try {
      final response = await _apiClient.delete(url); // adapte selon la méthode exposée par ApiClient
      final Map<String, dynamic> decoded =
      response.body.isNotEmpty ? json.decode(response.body) : {};

      if (response.statusCode == 200 && decoded['status'] == "OK") {
        return DeleteAccountResult(
          success: true,
          message: decoded['data']?['message'] ?? "Compte supprimé avec succès.",
        );
      }

      if (response.statusCode == 409 ||
          decoded['data']?['reason'] == "HAS_OBJECT_PROFILES") {
        return DeleteAccountResult(
          success: false,
          hasObjectProfiles: true,
          objectProfileCount:
          (decoded['data']?['object_profile_count'] as num?)?.toInt() ?? 0,
          message: decoded['message'] ??
              "Supprimez d'abord vos profils d'objets avant de supprimer votre compte.",
        );
      }

      return DeleteAccountResult(
        success: false,
        message: decoded['message'] ?? "Impossible de supprimer le compte.",
      );
    } catch (e) {
      print("💥 Erreur UserService (delete me) : $e");
      return const DeleteAccountResult(
        success: false,
        message: "Erreur réseau lors de la suppression du compte.",
      );
    }
  }


}