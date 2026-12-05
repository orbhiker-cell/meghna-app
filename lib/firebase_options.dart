// Firebase settings for the Meghna Marketing app (project meghna-marketing).
// Web is set up. iPhone, iPad, Mac and Android need their own apps added
// in Firebase before login works there.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    throw UnsupportedError(
      'Login is set up for the web version only so far. '
      'Run the app in Chrome, or add this device in Firebase.',
    );
  }

  static const FirebaseOptions web = FirebaseOptions(
      apiKey: 'AIzaSyB_KBo3m2GZQbNWMIS6dNdcMg1D3-brYlI',
      appId: '1:802979394302:web:c96d20212a8f4e6a536baf',
      messagingSenderId: '802979394302',
      projectId: 'meghna-marketing',
      authDomain: 'meghna-marketing.firebaseapp.com',
      storageBucket: 'meghna-marketing.firebasestorage.app',
  );
}
