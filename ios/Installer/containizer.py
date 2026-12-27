"""Installs Containizer on the iPhone that it runs on: siboot does the work, page.html is what the player sees of it.

containizer.py [link to the .ipa]
"""
import hashlib
import json
import os
import re
import sys
import urllib.parse

FOLDER = os.path.dirname(os.path.abspath(__file__))
SIBOOT = "8235cd5af825ebf86647dde80676bb4ba09f4b6094f5b16875d57801c90ca463"
OURS = "https://raw.githubusercontent.com/Developerelaman12/containizer-ios/main/ios/Config/clash-mi.yaml"
IPA = "https://github.com/Developerelaman12/containizer-ios/releases/latest/download/Containizer.ipa"
SAID = [
    (r"Local Network", "Разрешите доступ к локальной сети: он нужен, чтобы iPhone нашёл установщик. Если окно не появилось, "
                       "включите его: Настройки → Конфиденциальность → Локальная сеть."),
    (r"press Return", "Потом нажмите здесь ввод."),
    (r"Still off", "Доступа всё ещё нет, без него установка не пройдёт."),
    (r"Open this address", "Откройте этот адрес в браузере:"),
    (r"^http", None),
    (r"can't serve", "Не получилось открыть страницу. Закройте a-Shell mini и попробуйте ещё раз."),
    (r"runs in this window", "Установщик открыт. Не закрывайте это окно, пока Containizer не появится."),
    (r"siboot closed", "Установщик закрыт."),
]


def russian(text):
    """What siboot says in its window, for the player. None: not for the player."""
    plain = re.sub(r"\x1b\[[0-9;]*m", "", str(text))
    for sign, words in SAID:
        if re.search(sign, plain, re.I):
            return plain if words is None else words
    return None


def page(ipa):
    """The page with its links in it."""
    links = {
        "ipa": ipa,
        # From a-Shell the https address did not open the App Store on a real iPhone.
        "shop": "itms-apps://apps.apple.com/app/id6744321968",
        "settings": "clashmi://install-config?" + urllib.parse.urlencode({"name": "Containizer", "url": OURS}),
        "on": "clashmi://connect",
    }
    with open(os.path.join(FOLDER, "page.html"), encoding="utf-8") as file:
        # The text stands in a script.
        return file.read().replace("{/*links*/}", json.dumps(links).replace("<", "\\u003c")).encode()


def share_key(app, handoff, install, flow, log):
    """Containizer needs the same right as the installer: with the key in its folder, the player types one code and not two.
    Containizer moves it into the Keychain when it starts (PairingStore.takeIn)."""
    install_run = app.App.install_run

    def with_key(self, *what):
        done = install_run(self, *what)
        try:
            ours = max((e for e in install.installed() if e.original_id == "app.containizer"), key=lambda e: e.installed_at)
            handoff.write_into(self.device(), handoff.Target("Containizer", "pairingFile.plist"), ours.bundle_id, flow.load_record())
        except Exception as e:
            # Then Containizer makes one of its own, with a code.
            log("containizer: the key was not handed over: %s" % e)
        return done

    app.App.install_run = with_key


def main():
    if os.environ.get("TERM_PROGRAM") != "a-Shell":
        print("Установщик работает в программе a-Shell mini на iPhone.")
        return 1
    zipped = os.path.join(FOLDER, "siboot.zip")
    try:
        with open(zipped, "rb") as file:
            whole = hashlib.sha256(file.read()).hexdigest() == SIBOOT
    except OSError:
        whole = False
    if not whole or not os.path.exists(os.path.join(FOLDER, "page.html")):
        print("Файлы загрузились не полностью. Проверьте интернет и нажмите «Установить» ещё раз.")
        return 1
    ipa = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] else IPA
    # a-Shell keeps the modules of the command before.
    for name in [m for m in sys.modules if m == "siboot" or m.startswith("siboot.")]:
        del sys.modules[name]
    sys.path.insert(0, zipped)
    from siboot import app, handoff, install, main as siboot, web
    from siboot.log import line
    from siboot.pairing import flow

    def say(text="", *_):
        words = russian(text)
        if words:
            print(words, flush=True)

    ready = page(ipa)
    web.page = lambda: ready
    web.OPENABLE += ("clashmi://", "itms-apps://")
    siboot.say = siboot.lines = say
    siboot.first_start = lambda: None
    share_key(app, handoff, install, flow, line)
    print("Работает на siboot 2.5.0, автор Frizzle.", flush=True)
    return siboot.main([], False, {})


if __name__ == "__main__":
    sys.exit(main())
