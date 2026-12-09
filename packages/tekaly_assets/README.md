## tekaly_assets

Common assets

## Setup

`pubspec.yaml`:

```yaml
  tekaly_assets:
    git:
      url: https://github.com/tekartikprj/tekaly
      path: packages/tekaly_assets
```

## Usage

### Setup quick splash screen and icon in Flutter Web

`pubspec.yaml`:
```yaml
dependency:
  tekartik_web_splash:
    git:
      url: https://github.com/tekartik/app_web_utils.dart
      path: packages/web_splash

flutter:
  assets:
    - packages/tekaly_assets/img/tekartik_logo_256.png
    - packages/tekaly_assets/js/tekaly_splash.js
```

`web/index.html`:
```html
<head>
  ...
  <link rel="apple-touch-icon" href="assets/packages/tekaly_assets/img/tekartik_logo_256.png">

    ...
  <!-- Favicon -->
  <link rel="icon" type="image/png" href="assets/packages/tekaly_assets/img/tekartik_logo_256.png"/>
</head>
<body>
<script src="assets/packages/tekaly_assets/js/tekaly_splash.js"></script>
<script src="flutter_bootstrap.js" async></script>
</body>
```

`manifest.json`:
```json
  ...
  "icons": [
    {
      "src": "assets/packages/tekaly_assets/img/tekartik_logo_256.png",
      "sizes": "256x256",
      "type": "image/png"
    }
  ]
  ...
```

### The splash in the image of the app (`tekaly_app_splash.js`)

Instead of the tekartik logo, the app's own logo, its name and a spinner, in
its colors, light and dark as the device; the same element, hidden by
`webSplashHide()` of `tekartik_web_splash`. The logo stays in the middle,
the name and the spinner under it, as festenao's
`FestenaoSplashScreen(centerLogo: true)` and an Android launch screen: the
Flutter splash that follows does not move. Configured by the attributes of
its script tag, all optional (`data-dark-*` default to the light ones):

`pubspec.yaml`:
```yaml
flutter:
  assets:
    - packages/tekaly_assets/js/tekaly_app_splash.js
```

`web/index.html`:
```html
<body>
  <script src="assets/packages/tekaly_assets/js/tekaly_app_splash.js"
    data-logo="icons/Icon-192.png" data-name="My App"
    data-background="#FAF6F2" data-color="#1A1C20" data-accent="#1C5FB8"
    data-dark-background="#111318" data-dark-color="#E2E2E9"
    data-dark-accent="#ABC7FF"></script>
  <script src="flutter_bootstrap.js" async></script>
</body>
```

`data-logo` is shown 96 css pixels wide (a 192 pixels image), `data-color`
is the color of the name, `data-accent` the one of the spinner. Add
`?splash` to the url to keep it on screen (`tekartik_web_splash`).

`lib/main.dart`:
```dart
Future main() async {
  WidgetsFlutterBinding.ensureInitialized();
  webSplashReady();
  // optional init stuff
  ... 
  webSplashHide(); // Fadeout
  
  // Or
  // Future<void>.delayed(const Duration(milliseconds: 300))
  //    .then((_) => webSplashHide());
  runApp(...);
}
```
