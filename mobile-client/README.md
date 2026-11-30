# Mahd Mobile Application

This folder contains the Flutter mobile application for **Mahd**, an intelligent infant monitoring system.

## Application Development Team (UI & Firebase)

- **Razan:** Main user interfaces, monitoring features, and reports.
- **Gharsah:** Settings, additional features, and Firebase integration.

## Technologies

- Flutter and Dart
- Firebase Authentication and Cloud Firestore
- Microphone-based audio monitoring
- Local notifications (`flutter_local_notifications`)
- PDF report export
- On-device ONNX inference (Release 1 demo integration)

## Running the Application

1. Install Flutter and set up an Android emulator or connect an Android device.
2. Open a terminal in the `mobile-client` folder.
3. Install the dependencies:

   ```bash
   flutter pub get
   ```

4. Run the application:

   ```bash
   flutter run
   ```

   To select a specific device, use `flutter devices` followed by `flutter run -d <device-id>`.

> **Note:** You can preview the user interface using `flutter run -d chrome`, but microphone monitoring, local notifications, and native ONNX inference require a supported native platform. Use an Android emulator or physical device for audio and notification testing.

## Current Development Status

Core Release 1 features—including authentication, infant profile management, growth tracking, age-based care activities, calendar management, local notifications, monitoring history, and PDF report export—are implemented and integrated with Firebase.

For **Release 1 demonstration purposes only**, an experimental on-device ONNX cry-cause classifier is integrated into the mobile app to showcase end-to-end app functionality. In **Release 2**, the full **two-stage AI pipeline** (Cry Detection followed by Cry Cause Classification) will be deployed locally on the **Raspberry Pi** edge hardware and synchronized with the mobile application via Firebase.
