import 'package:flutter/material.dart';
import '../../../../l10n/generated/app_localizations.dart';

class AccountDeletionBlockedDialog {
  static Future<void> show(
      BuildContext context, {
        required String message,
        int objectProfileCount = 0,
        VoidCallback? onManageObjects,
      }) {
    final l10n = AppLocalizations.of(context)!;

    return showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.devices_other_rounded,
                  color: Colors.amber.shade800,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.accountDeletionBlockedTitle,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.accountDeletionBlockedDesc,
                style: const TextStyle(fontSize: 14, height: 1.45, color: Colors.black87),
              ),
              if (objectProfileCount > 0) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FA),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.black12),
                  ),
                  child: Text(
                    l10n.accountDeletionActiveProfiles(objectProfileCount),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l10n.understoodButton),
            ),
            if (onManageObjects != null)
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  onManageObjects();
                },
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(l10n.myObjectsButton),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E7D32),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}