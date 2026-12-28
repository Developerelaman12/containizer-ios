"""Installs Containizer on the iPhone that it runs on: siboot does the work, page.html is what the player sees of it.

containizer.py [link to the .ipa]
"""
import base64
import hashlib
import json
import os
import plistlib
import re
import sys
import urllib.parse

FOLDER = os.path.dirname(os.path.abspath(__file__))
SIBOOT = "8235cd5af825ebf86647dde80676bb4ba09f4b6094f5b16875d57801c90ca463"
OURS = "https://raw.githubusercontent.com/Developerelaman12/containizer-ios/main/ios/Config/clash-mi.yaml"
IPA = "https://github.com/Developerelaman12/containizer-ios/releases/latest/download/Containizer.ipa"
SAID = [
    (r"Local Network", "Разрешите доступ к локальной сети: он нужен, чтобы iPhone нашёл установщик. Если окно не появилось, "
                       "включите его: Настройки → Конфиденциальность → Локальная сеть.\n"
                       "Allow access to the local network, so that the iPhone finds the installer. If you see no question, "
                       "turn it on: Settings → Privacy & Security → Local Network."),
    (r"press Return", "Потом нажмите здесь ввод.\nThen press Return here."),
    (r"Still off", "Доступа всё ещё нет, без него установка не пройдёт.\nStill no access, and the installation needs it."),
    (r"Open this address", "Откройте этот адрес в браузере / Open this address in the browser:"),
    (r"^http", None),
    (r"can't serve", "Не получилось открыть страницу. Закройте a-Shell mini и попробуйте ещё раз.\n"
                     "The page did not open. Close a-Shell mini and try again."),
    (r"runs in this window", "Установщик открыт. Не закрывайте это окно, пока Containizer не появится.\n"
                             "The installer is open. Keep this window until Containizer appears."),
    (r"siboot closed", "Установщик закрыт. / The installer is closed."),
]


def plainly(text):
    """What siboot says in its window, for the player. Which language the player speaks is not known here, so it is both.
    None: not for the player."""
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


def sign_in(gs, account, team):
    """The sign-in in the form in which Containizer keeps it (Account in Engine/phone-key/src/apple.rs). No password: siboot
    does not have it any more either."""
    with gs.anisette_lock:
        computer = {"keychain_identifier": bytes(gs.anisette.keychain_id), "adi_pb": bytes(gs.anisette.adi_pb or b"")}
        server = gs.anisette.server
    if not computer["adi_pb"] or not account.xcode_token or not server.startswith("https://"):
        raise ValueError("there is nothing to hand over")
    return json.dumps({
        "apple_id": account.email, "team": team, "person": account.adsid,
        "token": {"token": account.xcode_token, "duration": 0, "expiry": int(account.xcode_expiry_ms)},
        "machine": base64.b64encode(plistlib.dumps(computer)).decode(), "server": server,
    }).encode()


def share(app, handoff, install, flow, log):
    """Containizer needs the same key and the same sign-in as the installer. With them in its folder the player types the code
    and the password once and not twice. When Containizer starts it moves both into the Keychain."""
    install_run = app.App.install_run

    def key(self, ours):
        handoff.write_into(self.device(), handoff.Target("Containizer", "pairingFile.plist"), ours.bundle_id, flow.load_record())

    def account(self, ours):
        files, whole = handoff._container(self.device(), ours.bundle_id)
        try:
            # Not in Documents, which the Files app shows.
            if whole:
                handoff.write_checked(files, "/Library/Application Support/apple-account.json", sign_in(*self.apple(), ours.team))
        finally:
            files.close()

    def and_share(self, *what):
        done = install_run(self, *what)
        for part in key, account:
            try:
                part(self, max((e for e in install.installed() if e.original_id == "app.containizer"), key=lambda e: e.installed_at))
            except Exception as e:
                # Then Containizer asks for it itself.
                log("containizer: %s: not handed over: %s" % (part.__name__, e))
        return done

    app.App.install_run = and_share


def main():
    if os.environ.get("TERM_PROGRAM") != "a-Shell":
        print("Установщик работает в программе a-Shell mini на iPhone.\nThe installer runs in the app a-Shell mini on an iPhone.")
        return 1
    zipped = os.path.join(FOLDER, "siboot.zip")
    try:
        with open(zipped, "rb") as file:
            whole = hashlib.sha256(file.read()).hexdigest() == SIBOOT
    except OSError:
        whole = False
    if not whole or not os.path.exists(os.path.join(FOLDER, "page.html")):
        print("Файлы загрузились не полностью. Проверьте интернет и нажмите «Установить» ещё раз.\nThe files were not fully downloaded. Check the internet and tap “Install” again.")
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
        words = plainly(text)
        if words:
            print(words, flush=True)

    ready = page(ipa)
    web.page = lambda: ready
    web.OPENABLE += ("clashmi://", "itms-apps://")
    siboot.say = siboot.lines = say
    siboot.first_start = lambda: None
    share(app, handoff, install, flow, line)
    print("Работает на siboot 2.5.0, автор Frizzle. / Runs on siboot 2.5.0 by Frizzle.", flush=True)
    return siboot.main([], False, {})


if __name__ == "__main__":
    sys.exit(main())
