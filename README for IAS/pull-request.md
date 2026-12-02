# Add authenticated campus notices on Android and iOS

## Problem

Practice 7 requires Firebase-backed sign-in, role-based dispatch and a private notice inbox on Android and iOS.

## Changes

- Add a Flutter application with profile editing, accessible campus themes, an administrator composer, and an offline Firestore inbox.
- Add Firebase Authentication, access rules, a trusted and idempotent delivery API, token ownership, and minimal visible push payloads.
- Include a credential-free demo, Firebase rules and API tests, an iOS and Android build workflow template, and a cloud setup guide for FCM/APNs.

## How to test

1. Start an Android emulator or iOS simulator and run `./scripts/demo <device-id>`.
2. Sign in as Administración and send one notice to Ana, one to Ana and Bruno, and one to all accounts.
3. Sign in as Bruno or Ana and verify that each inbox shows only the matching notices. Disconnect Firestore after syncing and open a cached notice.
4. Stop the demo and run `npm --prefix backend ci` and `npm --prefix backend test` with Node 22 and Java 21. The tests use real Firebase emulators and a delivery double.
5. Consult the evidence matrix for the mobile integration command and cloud push scenarios.

## Visual evidence

[Full-screen captures and the test matrix](https://github.com/LuisRan/p7/blob/feature/cloud-notifications/evidence/README.md)

Closes #1.
