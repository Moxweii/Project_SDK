# Установка и запуск

[← Город-78](../README.md)

Нужен установленный выделенный сервер Garry’s Mod (SteamCMD App ID `4020`).
Из корня репозитория выполните:

```bash
git submodule update --init --recursive
bash scripts/install-gamemodes.sh /путь/к/серверу-gmod
```

Укажите папку, внутри которой находится каталог `garrysmod`. Скрипт копирует
режимы в `garrysmod/gamemodes`, а фоны меню в `garrysmod/materials/project_sdk/menu`.
При повторном запуске он обновляет эти файлы. Настройки сервера, база и локальный
`helix.yml` сохраняются.

На Linux выполните из папки сервера:

```bash
./srcds_run -game garrysmod -console +gamemode project_sdk +map gm_construct +sv_lan 1
```

Подключитесь клиентом Garry’s Mod в той же сети. В меню персонажей переключите
фон между «Заводом», «Главной площадью» и «Лесом», затем создайте персонажа
во фракции «Жители». После переподключения проверьте, что фон сохранился,
а созданный персонаж доступен.
Если вы используете коллекцию Workshop, добавьте в неё
[Helix Content](https://steamcommunity.com/sharedfiles/filedetails/?id=1267236756).
