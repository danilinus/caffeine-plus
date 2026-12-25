<p align="center">
  <img src="docs/icon.png" alt="Значок Caffeine Plus" width="128">
</p>

<h1 align="center">Caffeine Plus</h1>

<p align="center">
  <b>Не даёт Mac уснуть, даже с закрытой крышкой</b><br>
  Маленькое приложение в строке меню, форк <a href="https://github.com/domzilla/Caffeine">Caffeine</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.6%2B-000000?logo=apple&logoColor=white" alt="macOS 14.6+">
  <img src="https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white" alt="Swift 5">
  <img src="https://img.shields.io/badge/license-MIT-f5a623" alt="Лицензия MIT">
</p>

<p align="center">
  <img src="docs/settings.webp" alt="Окно настроек Caffeine Plus" width="680">
</p>

---

## ☕ Возможности

| Функция | Что делает |
|---|---|
| ⏱ **Таймер** | от 5 минут до 5 часов или бессрочно |
| 🖥 **Не гасить дисплей** | если выключить, экран гаснет, а Mac продолжает работать |
| 💻 **Закрытая крышка** | Mac не засыпает, внешний монитор не нужен |
| 🔋 **Защита батареи** | при заряде ниже 20% засыпает с закрытой крышкой |
| 🚀 **Автозапуск** | при входе в систему |
| 🌍 **13 языков** | включая русский |

## 🖱 Как пользоваться

- **Левый клик** по чашке включает и выключает режим.
- **Правый клик** открывает меню: время, галочки и настройки.

## 📦 Установка

Нужны Xcode 26 и macOS 14.6 или новее. Проверено на Intel.

```bash
git clone https://github.com/danilinus/caffeine-plus.git
cd caffeine-plus
./scripts/build.sh
cp -R "build/Build/Products/Release/Caffeine Plus.app" /Applications/
```

## 🔐 Пароль администратора

При первом включении работы с закрытой крышкой приложение один раз спросит пароль и создаст файл `/etc/sudoers.d/caffeine-<id пользователя>`. Он разрешает без пароля только две команды:

```text
pmset -a disablesleep 0
pmset -a disablesleep 1
```

Чтобы отозвать разрешение, выйдите из приложения и выполните:

```bash
sudo rm /etc/sudoers.d/caffeine-$(id -u)
```

> [!WARNING]
> Закрытый ноутбук, который не спит, греется и разряжается. Не убирайте его в сумку в этом режиме.

Если приложение аварийно завершилось, обычный сон вернётся при следующем запуске.

## 🔀 Отличия от оригинала

Добавлены работа с закрытой крышкой, переключатель дисплея, защита батареи и автозапуск. Убраны автообновление и песочница: из неё нельзя переключать сон.

<details>
<summary><b>🇬🇧 In English</b></summary>

<br>

**Caffeine Plus** is a fork of Caffeine that can also keep a MacBook awake with the lid closed.

- Left click the cup to turn it on or off, right click for the menu.
- Optional: keep the display on, keep running with the lid closed, launch at login.
- Below 20% battery it lets the Mac sleep when the lid is closed.
- The first use of the lid option asks for an administrator password and adds a `sudoers` rule for the two `pmset disablesleep` commands.
- Build with `./scripts/build.sh` (Xcode 26, macOS 14.6+, tested on Intel).

A closed laptop that stays awake gets warm and drains its battery, so do not put it in a bag.

</details>

## 👥 Авторы и лицензия

Caffeine создал **Tomas Franzén**, дорабатывали **Michael Jones** и **Dominic Rodemer**.
Caffeine Plus: **Danila Halkevich**.

Лицензия [MIT](LICENSE).
