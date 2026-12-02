# Gem VPN

VPN-клиент для Windows x64 и Android ARM64 на базе Flutter и Mihomo.

**[Скачать Gem VPN](https://github.com/TemKa90/GemVPN/releases/latest)** · **[Бот и подписка](https://t.me/Gem_VPN_bot)**

| Устройство | Файл в релизе |
| --- | --- |
| Windows 10/11 x64 | `windows-amd64-setup.exe` — установщик |
| Windows без установки | `windows-amd64-portable.zip` — распаковать целиком, запустить `GemVPN.exe` |
| Android ARM64 | `android-arm64.apk` |

## Подключение

1. В боте откройте **Подключение**, выберите устройство и скопируйте личную ссылку подписки.
2. Установите клиент, прочитайте условия первого запуска и добавьте подписку через **Добавить конфиг → Добавить из буфера**.
3. Выберите локацию и нажмите кнопку подключения. На Android подтвердите создание VPN-соединения.

В Windows системный прокси охватывает приложения, которые его поддерживают; для системного туннеля включите TUN. В режиме **Правило** используются правила подписки, в **Глобальном** трафик, попавший в клиент, идёт через выбранный прокси, в **Прямом** — напрямую.

Простой режим переключается в настройках. Личная ссылка даёт доступ к подписке: передавайте другим людям приложение, а не свою ссылку.

## Сборка

Нужны Flutter 3.50.1, Go 1.27.1 и Rust. Для Windows также нужны Visual Studio C++ и Inno Setup 6; для Android — Java 17, Android SDK и NDK r28c. Исходники Mihomo и локальных плагинов включены в репозиторий.

```sh
flutter pub get
flutter analyze --no-fatal-infos
dart tool/package.dart windows --arch amd64 --env stable
dart tool/package.dart android --arch arm64 --env stable
```

Запускайте команду нужной платформы; Windows собирается на Windows. Версия берётся из `pubspec.yaml`, результаты появляются в `dist/`. При изменении моделей или провайдеров выполните `dart run build_runner build --delete-conflicting-outputs`; после изменения переводов — `flutter gen-l10n`. Генерируемые файлы вручную не редактируются.

Для безопасного локального запуска без изменения сетевых настроек компьютера:

```sh
flutter run --dart-define=SAFE_MODE=true
```

GitHub Actions проверяет основную ветку и pull requests. Тег `vX.Y.Z` должен совпадать с версией в `pubspec.yaml`; номер сборки после `+` также увеличивается. По тегу собираются Windows и тестовый Android APK с суффиксом приложения `.dev`; Windows публикуется в Releases.

Публичный Android APK подписывается отдельно с переменными `GEM_ANDROID_KEYSTORE`, `GEM_ANDROID_KEY_ALIAS`, `GEM_ANDROID_SIGN_PASSWORD` и добавляется в тот же релиз с обновлённым списком SHA-256. Ключи подписи и личные настройки в Git не хранятся.

## Лицензия

Gem VPN основан на [FlClash](https://github.com/Vialibrex/FlClash) и распространяется по [GNU GPL v3](LICENSE). Исходники Mihomo, Prism UI и других компонентов сохранены с их лицензиями и уведомлениями об авторстве. Базовые коммиты: FlClash `deba70d8`, Mihomo `fea29264`, Prism UI `cae9a435`.

История выпусков Gem VPN доступна в [Releases](https://github.com/TemKa90/GemVPN/releases). `CHANGELOG.md` и `changelog.json` содержат унаследованную историю FlClash и используются инструментами подготовки заметок о выпуске.
