# Установка и запуск

[← Город-78](../README.md)

Нужен установленный выделенный сервер Garry’s Mod (SteamCMD App ID `4020`).
Из корня репозитория выполните:

```bash
git submodule update --init --recursive
bash scripts/install-gamemodes.sh /путь/к/серверу-gmod
```

Укажите папку, внутри которой находится каталог `garrysmod`. Скрипт копирует
режимы в `garrysmod/gamemodes`. При повторном запуске он обновляет файлы режима
и фреймворка. Настройки сервера, база и локальный `helix.yml` сохраняются.

На Linux выполните из папки сервера:

```bash
./srcds_run -game garrysmod -console +gamemode project_sdk +map gm_construct +sv_lan 1
```

Подключитесь клиентом Garry’s Mod в той же сети и создайте персонажа во
фракции «Жители». После переподключения созданный персонаж должен быть доступен.
Если вы используете коллекцию Workshop, добавьте в неё
[Helix Content](https://steamcommunity.com/sharedfiles/filedetails/?id=1267236756).
