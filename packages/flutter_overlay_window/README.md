# PetServe overlay

Local copy of [flutter_overlay_window 1.0.2](https://pub.dev/packages/flutter_overlay_window/versions/1.0.2), MIT. See LICENSE. Only the Dart interface and Android implementation are bundled. Upstream pub archive SHA-256 is 1cf8c180747c04b28bab12159b68ff8525ea9bb5210af959838a255345b5d74b.

PetServe needs the overlay service's touch lifecycle, system insets, notification and window bounds. Upstream clamps the window to the visible display. The local service animates the compact pet to the edge and shrinks its native window, so taps outside the strip reach the underlying app. Keep the Dart 96 dp window and 84 dp avatar constants in sync with PetEdge. The host uses center gravity. Menu, chat and speech bubbles are excluded by the resize hook. PetEdge uses local preferences and the petserve/edge channel shared by both Flutter engines.

When upgrading, port the hooks in OverlayService and FlutterOverlayWindowPlugin and retain EdgePolicy, PetEdge and EdgePolicyTest. The Dart interface only has local identifier cleanup. The notification action resumes the current overlay. No additional Android permissions are required.
