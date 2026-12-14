import 'package:firebase_core/firebase_core.dart';

/// Firebase options for the masroufi-home-budget project.
///
/// These come from the project's own config in the Firebase console. The API
/// key is a public client identifier, not a secret: it only grants what the
/// security rules and the enabled APIs allow.
const String kHouseholdCollection = 'households';

FirebaseOptions firebaseOptions() => const FirebaseOptions(
  apiKey: 'AIzaSyBqkWay19K-lAggA-HQIAcg4l13UrXS7LQ',
  appId: '1:601668436312:android:fef692c6a3654290b1252d',
  messagingSenderId: '601668436312',
  projectId: 'masroufi-home-budget',
  storageBucket: 'masroufi-home-budget.firebasestorage.app',
  authDomain: 'masroufi-home-budget.firebaseapp.com',
);

const FirebaseOptions firebaseWebOptions = FirebaseOptions(
  apiKey: 'AIzaSyBqkWay19K-lAggA-HQIAcg4l13UrXS7LQ',
  appId: '1:601668436312:web:61369ed9863c0201b1252d',
  messagingSenderId: '601668436312',
  projectId: 'masroufi-home-budget',
  storageBucket: 'masroufi-home-budget.firebasestorage.app',
  authDomain: 'masroufi-home-budget.firebaseapp.com',
);
