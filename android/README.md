# Из чего собран Containizer для Android

Здесь то, что мы меняем в открытых программах внутри версии для Android, и адреса их исходного кода. Само приложение для Android пока закрыто.

`pack.py` правит готовые файлы Wine и библиотек, ничего в них не добавляя:

- путь к библиотекам Termux заменён на соседнюю папку, потому что чужую папку Android не покажет;
- папка, где Wine встречается со своим сервером, перенесена в папку приложения;
- диск Y указывает на память телефона;
- в списке размеров экрана вместо четырёх размеров 4:3 стоят широкие: 960×540, 1280×720, 1600×900 и 1920×1080.

```bash
python3 pack.py <папка с распакованными пакетами Termux>
```

| Что | Версия | Исходный код |
|---|---|---|
| Wine и FEX | Hangover 11.16 | [AndreRH/hangover](https://github.com/AndreRH/hangover) |
| DXVK и DXVK-Sarek | 3.2.1 и 1.15.0 | [doitsujin/dxvk](https://github.com/doitsujin/dxvk), [pythonlover02/dxvk-sarek](https://github.com/pythonlover02/dxvk-sarek) |
| Turnip | Mesa 26.3.3 | [mesa/mesa](https://gitlab.freedesktop.org/mesa/mesa) |
| Библиотеки и правки к ним | пакеты Termux | [termux/termux-packages](https://github.com/termux/termux-packages) |

Wine распространяется по LGPL-2.1 или новее, тексты всех лицензий есть в приложении: «Телефон» → «Лицензии». Для `pack.py` действует лицензия этого репозитория.
