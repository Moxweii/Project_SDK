# Project SDK

Стартовый ролевой режим `project_sdk` для Garry’s Mod на базе Helix.
Фреймворк подключён как Git-подмодуль в `gamemodes/helix`, а код режима находится в
`gamemodes/project_sdk`. Фракция «Жители» доступна всем при создании персонажа.
Для хранения данных Helix по умолчанию использует встроенную SQLite.

## Установка на сервер

Нужен установленный выделенный сервер Garry’s Mod (SteamCMD App ID `4020`).
Из корня этого репозитория выполните:

```bash
git submodule update --init --recursive
bash scripts/install-gamemodes.sh /путь/к/серверу-gmod
```

Укажите папку, внутри которой находится каталог `garrysmod`. Скрипт копирует
режимы в `garrysmod/gamemodes`. При повторном запуске он обновляет файлы режима
и фреймворка. Настройки сервера, база и локальный `helix.yml` сохраняются.

## Проверочный запуск

На Linux выполните из папки сервера:

```bash
./srcds_run -game garrysmod -console +gamemode project_sdk +map gm_construct +sv_lan 1
```

Подключитесь клиентом Garry’s Mod в той же сети и создайте персонажа во
фракции «Жители». После переподключения созданный персонаж должен быть доступен.
Если вы используете коллекцию Workshop, добавьте в неё
[Helix Content](https://steamcommunity.com/sharedfiles/filedetails/?id=1267236756).
