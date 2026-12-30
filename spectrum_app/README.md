# Spectrum (Flutter)
1. Backend: in ../spectrum run `npm install && npm start`.
2. App: in this folder run
       flutter create . --platforms=android,ios
       flutter pub get
       flutter run
The default server address suits the Android emulator. Otherwise add
    --dart-define=API_URL=http://localhost:3000        (iOS simulator)
    --dart-define=API_URL=http://YOUR_COMPUTER_IP:3000 (real phone, same Wi-Fi)
For a release build, add the INTERNET permission to android/app/src/main/AndroidManifest.xml and serve the backend over HTTPS.
