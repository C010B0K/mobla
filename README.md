# Кина и игр — мобильное приложение

Flutter-оболочка (WebView) каталога фильмов, сериалов и игр для компании.
Подключается к серверу каталога (FastAPI) и работает поверх него как нативное
приложение: системный «Поделиться», виброотклик, pull-to-refresh,
экран ошибки с «Повторить», Android Back по истории.

## Сборка

### iOS
```bash
flutter pub get
flutter build ipa
# или для запуска на устройстве/симуляторе:
cd ios && pod install && cd ..
open ios/Runner.xcworkspace   # затем Run из Xcode
```
Сервер, к которому подключается приложение, задан в `lib/config.dart`
(`kBaseUrl`) и меняется без правки кода:
```bash
flutter build ipa --dart-define=CATALOG_BASE_URL=https://vash-server:8000
```

### Android
```bash
flutter build apk --release
```

## Адрес сервера

По умолчанию приложение подключается к серверу, адрес которого задан при
сборке (`--dart-define=CATALOG_BASE_URL`). Текущий адрес — `lib/config.dart`.
