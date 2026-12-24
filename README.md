# Rádio Kiss (GTK4 / Libadwaita)

[![Release](https://img.shields.io/github/v/release/JrkNov/KissRadio?label=Vyd%C3%A1n%C3%AD&color=blue)](https://github.com/releases) [![License](https://img.shields.io/github/license/JrkNov/KissRadio?label=Licence&color=green)](LICENSE) ![Platform](https://img.shields.io/badge/Platforma-Debian%20%2F%20Ubuntu-A81D33?logo=debian)


![Rádio Kiss](screenshot.png)

Jednoduchý a moderní nativní přehrávač českého **Rádia Kiss** pro desktopové prostředí GNOME (Debian / Ubuntu). Aplikace je napsaná v jazyce **Vala** s využitím **GTK4**, **Libadwaita** a multimediálního frameworku **GStreamer**.

## Hlavní funkce

* **Živé vysílání v MP3:** Přehrává oficiální HTTPS stream Rádia Kiss (play.cz).
* **Zobrazení aktuální skladby:** Automaticky čte ICY metadata ze streamu a zobrazuje interpreta i název právě hrané skladby.
* **Integrace do systému (MPRIS):** Ovládání přehrávání a zobrazení názvu skladby přímo v horní liště GNOME / na zamykací obrazovce.
* **Nezávislá hlasitost:** Posuvník hlasitosti uvnitř aplikace s automatickým uložením poslední nastavené úrovně (neovlivňuje celkovou hlasitost systému).
* **Ovládání myší a klávesnicí:** Změna hlasitosti kolečkem myši kdekoliv v okně aplikace.

## Klávesové zkratky a ovládání

| Ovládací prvek | Akce |
| :--- | :--- |
| Mezerník | Spustit / Zastavit přehrávání |
| Šipka nahoru / dolů | Zvýšit / Snížit hlasitost o 5 % |
| Kolečko myši (nad oknem) | Zvýšit / Snížit hlasitost o 5 % |
| M | Ztlumit zvuk (Mute) / Obnovit původní hlasitost |

## Závislosti pro sestavení

```bash
sudo apt update
sudo apt install debhelper-compat meson ninja-build valac libgtk-4-dev libadwaita-1-dev libgstreamer1.0-dev gstreamer1.0-plugins-base gstreamer1.0-plugins-good
```

## Sestavení a instalace .deb balíčku

```bash
dpkg-buildpackage -us -uc -b
sudo apt install ../kiss-radio_1.4.1-1_amd64.deb
```

## Sestavení pro vývoj (Meson)

```bash
meson setup builddir
meson compile -C builddir
./builddir/kiss-radio
```
