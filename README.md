# Gem VPN

Клиент для Windows x64 и Android ARM64 на общей кодовой базе Flutter. В простом режиме можно добавить подписку, проверить задержку локаций и подключиться к выбранному серверу.

**[Скачать Gem VPN](https://github.com/TemKa90/GemVPN/releases)**

| Устройство | Какой файл выбрать |
| --- | --- |
| Windows 10/11 x64 | Установщик `windows-amd64-setup.exe` |
| Windows без установки | Архив `windows-amd64-portable.zip`, распакуйте его целиком и запустите `GemVPN.exe` |
| Телефон Android ARM64 | Подписанный файл `android-arm64.apk` |

## Подключение

В [боте Gem VPN](https://t.me/Gem_VPN_bot) откройте **Подключение**, выберите устройство и скопируйте подписку. В клиенте нажмите **Добавить конфиг → Добавить из буфера**, выберите локацию и нажмите кнопку подключения.

## Сборка и релизы

GitHub Actions проверяет изменения в основной ветке и pull requests. Тег вида `v0.2.11` должен совпадать с версией в `pubspec.yaml`. При выпуске увеличьте также номер после `+`. По тегу Actions собирает установщик и ZIP для Windows, проверяет сборку Android и публикует Windows в Releases. Тестовый APK из Actions имеет идентификатор приложения с суффиксом `.dev`.

Для подписи публичного Android-приложения владелец передаёт локальному процессу сборки переменные `GEM_ANDROID_KEYSTORE`, `GEM_ANDROID_KEY_ALIAS` и `GEM_ANDROID_SIGN_PASSWORD`. Подписанный APK добавляется в тот же релиз вместе с обновлённым списком SHA-256. Ранее установленная тестовая версия и публичная версия устанавливаются отдельно.

Команды для сборки из исходников с Flutter 3.50.1 и Go 1.27.1:

```sh
flutter pub get
dart tool/package.dart windows --arch amd64 --env stable --tag v0.2.11
dart tool/package.dart android --arch arm64 --env stable --tag v0.2.11
```

Windows собирается на Windows с Visual Studio C++, Rust и Inno Setup 6. Для Android нужны Java 17, Android SDK и NDK r28c. Подробности первого подключения приведены в [руководстве](GEM-VPN.md).

## Исходные проекты

Gem VPN основан на [FlClash](https://github.com/Vialibrex/FlClash) и распространяется по [GNU GPL v3](LICENSE). В репозитории сохранены исходники Mihomo и Prism UI с их лицензиями. Базовые версии FlClash, Mihomo и Prism UI соответствуют коммитам `deba70d8`, `fea29264` и `cae9a435`.
