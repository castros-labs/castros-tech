package pt.castroslabs.tech

import io.flutter.embedding.android.FlutterFragmentActivity

/**
 * FlutterFragmentActivity: required by local_auth. In Tech the biometric lock and FLAG_SECURE are
 * optional and off by default (RF-TECH-59/60); castros_core's SecureWindow switches FLAG_SECURE.
 */
class MainActivity : FlutterFragmentActivity()
