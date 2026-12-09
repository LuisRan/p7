# Aviso Campus

ESCOM / IPN, Native Mobile Application Development, Practice 7, group 7CV4. Aviso Campus lets students receive academic announcements and lets administrators address one, several, or all eligible accounts.

[Español](README.md) · [Evidence and test matrix](evidence/README.md) · [Architecture and decisions](<README for IAS/README.md>)

## Run from a clone

Install Flutter **3.38.9**, Node 22 and Java 21. For Android, install the Android SDK and use JDK 21. If Flutter selects another JDK, run `flutter config --jdk-dir="$JAVA_HOME"`. Accept the licences with `flutter doctor --android-licenses`, and start an Android emulator. For iOS, use macOS with Xcode, CocoaPods and a booted iPhone simulator. Find the device ID with `flutter devices`.

```sh
git clone https://github.com/LuisRan/p7.git
cd p7
./scripts/demo
```

The script starts the Firebase Authentication and Firestore emulators, seeds three accounts, starts the API, and launches the mobile app. With several devices connected you can pass one ID, for example `./scripts/demo emulator-5554`. The first run downloads dependencies. The local Node and Java startup was verified from a clean clone. To use Docker Compose, run `P7_DEMO_BACKEND=docker ./scripts/demo` and later stop that stack with `docker compose down`. To keep the backend running in a separate terminal, run `npm --prefix backend ci` and `npm --prefix backend run demo`; in a second terminal use `./scripts/mobile <device-id>`.

| Account | Email | Role |
| --- | --- | --- |
| Ana | `ana@example.test` | Student |
| Bruno | `bruno@example.test` | Student |
| Administración | `admin@example.test` | Administrator |

The emulator password is `AvisoDemo2026!` for all accounts. The sign-in screen provides shortcuts.

1. Sign in as Administración. In **Enviar**, send one notice to Ana, one to Ana and Bruno, and one with **Todas las cuentas autorizadas** enabled.
2. Sign in as Bruno and open **Historial**. His inbox contains the two-account and general notices. Ana also receives the individual notice.
3. Load an inbox while connected, then disconnect and open a previously synchronized notice. Firestore serves the account’s local copy and resumes synchronization when the connection returns.
4. Open **Tema y apariencia** to switch between IPN Burgundy and ESCOM Blue, and between system, light and dark appearance.

The default mode uses Firebase emulators to demonstrate the inbox flow without cloud credentials. Remote notifications require a Firebase project, an HTTPS API and platform setup. Follow the [cloud and push guide](<README for IAS/cloud.md>).

## Self-hosted mode over SSH

The optional self-hosted backend stores accounts, profiles and notices in persistent SQLite and runs behind a private Docker gateway. The Flutter client connects through an SSH forward and keeps a per-account inbox cache. The server and tunnel passed verification. End-to-end tests passed on Android API 37 and a simulated iPhone 18 Pro Max using the same remote API and SQLite database over SSH. The screenshots below show the Firebase Emulator Suite demo. [Self-hosted screenshots in the main README](README.md#capturas-con-el-servidor-por-ssh). Self-hosted notices synchronize with the inbox. Remote FCM/APNs notifications still require the corresponding provider configuration. [Deployment and connection guide](deploy/self-hosted/README.md)

## App screenshots

The integration test captured these screens with the Firebase emulators. The admin panel shows notices saved in each recipient’s inbox.

| Flow | Android · API 37 emulator | iOS · 27.2 simulator |
| --- | --- | --- |
| Send results | <img src="evidence/android/03-envio.png" alt="Send results on Android" width="280"> | <img src="evidence/ios/03-envio.png" alt="Send results on iOS" width="280"> |
| Offline inbox | <img src="evidence/android/05-sin-red.png" alt="Cached inbox on Android" width="280"> | <img src="evidence/ios/05-sin-red.png" alt="Cached inbox on iOS" width="280"> |

[Full gallery and test matrix](evidence/README.md).

## Checks

Run `npm --prefix backend ci` and `npm --prefix backend test` with the emulator ports free. In `mobile/`, run `flutter pub get --enforce-lockfile`, `flutter analyze` and `flutter build apk --debug`. On macOS with Xcode, run `flutter build ios --debug --simulator`. The [CI template](.github/practice-checks.template.yml) defines jobs for the rules and API suites and both platform builds. The [test matrix](evidence/README.md) records the environments and outcomes.
