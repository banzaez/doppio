# Релизы и CI/CD

## Ветки и автоматизация

- **`dev`** — основная ветка разработки. При открытии Pull Request в `main` запускается [ci.yml](.github/workflows/ci.yml) (`swift test` и сборка Release-бинарника для `arm64` на `macos-latest` — подготовка к macOS 28, где поддерживаются только Apple Silicon Mac).
- **`main`** — релизная ветка. При `push` (мердже) в `main` запускается [release.yml](.github/workflows/release.yml).

## Как выпустить релиз

1. В ветке `dev` обновите `VERSION` и `BUILD` в файле `VERSION`, например:
   ```env
   VERSION=1.6.2
   BUILD=12
   ```
2. Убедитесь, что CI на `dev` / PR в `main` прошёл успешно.
3. Смерджите `dev` в `main`.
4. Workflow [release.yml](.github/workflows/release.yml) автоматически:
   - проверит, что тега `v<VERSION>` ещё нет;
   - запустит `swift test`;
   - соберёт `Doppio.app` через `./build_app.sh` и упакует `Doppio-v<VERSION>-macOS.zip`;
   - обновит и подпишет `appcast.xml` (если задан секрет `SPARKLE_PRIVATE_KEY`) и закоммитит его в `main` с `[skip ci]`;
   - создаст тег `v<VERSION>` и опубликует GitHub Release с архивом и `appcast.xml`.

> `build_app.sh` используется в CI и для локальной сборки `.app` — удалять его не нужно.

## GitHub Secrets

В **Settings → Secrets and variables → Actions** можно задать:

| Секрет | Назначение | Обязательность |
|---|---|---|
| `SPARKLE_PRIVATE_KEY` | Содержимое `certificates/sparkle_priv.key` для Ed25519-подписи `appcast.xml` | Нужен для автообновлений Sparkle |
| `MACOS_CERTIFICATE_P12` | Сертификат подписи `.p12` в base64 (`base64 -i cert.p12 \| pbcopy`) | Опционально (без него будет ad-hoc подпись `-`) |
| `MACOS_CERTIFICATE_PASSWORD` | Пароль от `.p12` | Нужен, если задан `MACOS_CERTIFICATE_P12` |
