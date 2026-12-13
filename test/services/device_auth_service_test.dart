import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:motocare/services/device_auth_service.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MethodChannel channel;
  late DeviceAuthService service;

  setUp(() {
    channel = MethodChannel("com.muhamadrafli.motocare/device_recovery");
    service = DeviceAuthService(channel: channel);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          final args = call.arguments as Map?;

          switch (call.method) {
            case "registerDevice":
              return <String, dynamic>{
                "alias": "motocare_device_1_fp-a",
                "device_id": "fp-a",
                "encrypted_recovery_secret": "ciphertext-base64",
                "nonce": "nonce-device-a",
                "keystore_backed": "software",
              };

            case "authenticateDecrypt":
              if (args!["user_id"] != 1) {
                throw PlatformException(
                  code: "user_id_mismatch",
                  message: "user_id tidak cocok",
                );
              }
              if (args["device_id"] != "fp-a") {
                throw PlatformException(
                  code: "device_id_mismatch",
                  message: "device_id tidak cocok",
                );
              }
              if (args["encrypted_recovery_secret"] == "tampered") {
                throw PlatformException(
                  code: "ciphertext_invalid",
                  message: "ciphertext dimodifikasi",
                );
              }
              if (args["encrypted_recovery_secret"] == "cancel") {
                throw PlatformException(
                  code: "user_cancelled",
                  message: "dibatalkan pengguna",
                );
              }
              if (args["encrypted_recovery_secret"] == "fail") {
                throw PlatformException(
                  code: "auth_failed",
                  message: "autentikasi gagal",
                );
              }
              if (args["encrypted_recovery_secret"] == "missing") {
                throw PlatformException(
                  code: "device_key_not_found",
                  message: "kunci tidak ditemukan",
                );
              }
              return <String, dynamic>{"ok": true, "nonce": "nonce-device-a"};

            case "revokeDevice":
              return <String, dynamic>{"revoked": true};

            case "checkDeviceKey":
              return args!["alias"] == "known-alias"
                  ? <String, dynamic>{
                      "exists": true,
                      "hardwareBacked": false,
                      "keyUsable": true,
                    }
                  : <String, dynamic>{
                      "exists": false,
                      "hardwareBacked": false,
                      "keyUsable": false,
                    };

            case "testKeyUsage":
              return <String, dynamic>{
                "status": "valid",
                "hardwareBacked": false,
              };

            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group("DeviceAuthService (mock channel)", () {
    test(
      "registerDevice mengembalikan alias, device_id, ciphertext, dan nonce",
      () async {
        final result = await service.registerDevice(
          userId: 1,
          deviceName: "HP Satu",
          deviceId: "fp-a",
        );
        expect(result["alias"], "motocare_device_1_fp-a");
        expect(result["device_id"], "fp-a");
        expect(result["encrypted_recovery_secret"], "ciphertext-base64");
        expect(result["nonce"], "nonce-device-a");
        expect(result["keystore_backed"], "software");
      },
    );

    test("authenticateDecrypt sukses dengan payload valid", () async {
      final result = await service.authenticateDecrypt(
        userId: 1,
        deviceId: "fp-a",
        alias: "motocare_device_1_fp-a",
        encryptedRecoverySecret: "ciphertext-base64",
      );
      expect(result["ok"], isTrue);
      expect(result["nonce"], "nonce-device-a");
    });

    test("user_id salah ditolak", () async {
      expect(
        () => service.authenticateDecrypt(
          userId: 999,
          deviceId: "fp-a",
          alias: "motocare_device_1_fp-a",
          encryptedRecoverySecret: "ciphertext-base64",
        ),
        throwsA(
          isA<DeviceAuthException>().having(
            (e) => e.code,
            "code",
            "user_id_mismatch",
          ),
        ),
      );
    });

    test("device_id salah ditolak", () async {
      expect(
        () => service.authenticateDecrypt(
          userId: 1,
          deviceId: "fp-b",
          alias: "motocare_device_1_fp-a",
          encryptedRecoverySecret: "ciphertext-base64",
        ),
        throwsA(
          isA<DeviceAuthException>().having(
            (e) => e.code,
            "code",
            "device_id_mismatch",
          ),
        ),
      );
    });

    test("ciphertext dimodifikasi ditolak", () async {
      expect(
        () => service.authenticateDecrypt(
          userId: 1,
          deviceId: "fp-a",
          alias: "motocare_device_1_fp-a",
          encryptedRecoverySecret: "tampered",
        ),
        throwsA(
          isA<DeviceAuthException>().having(
            (e) => e.code,
            "code",
            "ciphertext_invalid",
          ),
        ),
      );
    });

    test("autentikasi dibatalkan pengguna", () async {
      expect(
        () => service.authenticateDecrypt(
          userId: 1,
          deviceId: "fp-a",
          alias: "motocare_device_1_fp-a",
          encryptedRecoverySecret: "cancel",
        ),
        throwsA(
          isA<DeviceAuthException>().having(
            (e) => e.code,
            "code",
            "user_cancelled",
          ),
        ),
      );
    });

    test("autentikasi gagal", () async {
      expect(
        () => service.authenticateDecrypt(
          userId: 1,
          deviceId: "fp-a",
          alias: "motocare_device_1_fp-a",
          encryptedRecoverySecret: "fail",
        ),
        throwsA(
          isA<DeviceAuthException>().having(
            (e) => e.code,
            "code",
            "auth_failed",
          ),
        ),
      );
    });

    test("kunci perangkat tidak ditemukan", () async {
      expect(
        () => service.authenticateDecrypt(
          userId: 1,
          deviceId: "fp-a",
          alias: "motocare_device_1_fp-a",
          encryptedRecoverySecret: "missing",
        ),
        throwsA(
          isA<DeviceAuthException>().having(
            (e) => e.code,
            "code",
            "device_key_not_found",
          ),
        ),
      );
    });

    test("revokeDevice mengembalikan revoked true", () async {
      final result = await service.revokeDevice(
        alias: "motocare_device_1_fp-a",
      );
      expect(result["revoked"], isTrue);
    });

    test("checkDeviceKey mengenal alias yang tersedia", () async {
      final status = await service.checkDeviceKey(alias: "known-alias");
      expect(status.exists, isTrue);
      expect(status.keyUsable, isTrue);
      final status2 = await service.checkDeviceKey(alias: "unknown-alias");
      expect(status2.exists, isFalse);
    });
  });
}
