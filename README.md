# Mahd: Real-Time Edge-AI Cry Analysis for Smart Infant Monitoring

## Introduction
**Mahd** is a privacy-conscious, Edge-to-Cloud infant monitoring system designed to detect infant crying, classify its likely cause, monitor room environment conditions, and deliver real-time alerts to caregivers. Raw audio is processed locally on the edge device to preserve family privacy, while structured monitoring insights are synchronized through the cloud to the mobile application.

## Repository Structure
- [`ai-audio-model/`](ai-audio-model/README.md) — Two-stage AI audio classification overview (Cry Detection & Cry Cause Classification) and link to the centralized Google Drive/Colab workspace.
- [`mobile-client/`](mobile-client/README.md) — Cross-platform Flutter mobile application integrated with Firebase Authentication, Cloud Firestore, local notifications, PDF export, and a Release 1 on-device ONNX demo.
- `edge-raspberrypi/` — Edge computing scripts for Raspberry Pi 5 hardware integration *(planned for Release 2)*.

## Technologies Used
- **Artificial Intelligence:** Two-Stage Audio Classification (Cry Detection & Cry Cause Classification), Python, ONNX Runtime
- **Edge Computing & IoT (Release 2):** Raspberry Pi 5, Python, ReSpeaker XVF3800 4-Mic Array, SHT45 Temp/Humidity Sensor, CQRobot Speaker, Raspberry Pi Camera Module 3
- **Mobile Development:** Flutter, Dart
- **Cloud & Backend:** Firebase (Authentication & Cloud Firestore)

## Getting Started
1. **AI Model:** See [`ai-audio-model/README.md`](ai-audio-model/README.md) for the two-stage architecture and access to the centralized Google Drive workspace.
2. **Mobile App:** Follow the setup and run instructions in [`mobile-client/README.md`](mobile-client/README.md) (`flutter pub get` then `flutter run` inside `mobile-client/`).
3. **Edge System:** Hardware integration and on-device deployment scripts will be added to `edge-raspberrypi/` during Release 2.

## AI Disclosure
Generative AI tools (such as ChatGPT, Claude, and Gemini/Antigravity) were used as development assistants for code refactoring, debugging support, test-case drafting, and documentation proofreading. All system architecture decisions, machine learning pipeline design, model training and evaluation, integration, and final verification were conducted, reviewed, and validated by the Mahd project team.
