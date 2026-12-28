#!/usr/bin/env python3
"""make.py <catalogue.json> [pages]: the free Windows games of itch.io, for the library in the app.

Reads the lists that itch.io offers to programs (https://github.com/itchio/itch.io/blob/master/docs/api/overview.md), slowly
and never the pages that its robots.txt closes. Games for adults are marked: the app shows them only to those who say that they
are 18. checked.json comes first: games that ran on an iPhone. If much less comes than there was, the old file stays."""
import concurrent.futures as cf, datetime, json, os, re, sys, time, unicodedata, urllib.request
import xml.etree.ElementTree as xml

SITE = "https://itch.io/games/free"
# The names on the right are those of Genre in Core/Catalogue.swift. itch.io knows some genres only as tags.
LISTS = {f"genre-{g}/platform-windows": g for g in ("action", "adventure", "platformer", "puzzle", "rpg", "shooter", "simulation", "sports", "strategy", "visual-novel")}
LISTS |= {f"platform-windows/tag-{g}": g for g in ("horror", "racing", "fighting", "survival", "rhythm", "card-game")}
ADULT = [f"platform-windows/tag-{t}" for t in ("adult", "erotic", "nsfw", "hentai", "porn", "lewd", "18", "eroge", "sexy", "nudity")]
# itch.io forbids such games anyway. If one slips through, it does not get here.
NEVER = [f"platform-windows/tag-{t}" for t in ("loli", "lolicon", "shota", "shotacon")]
LEAST = 1000


def read(path, page):
    """One page of a list. Empty after the last one, and for a list that itch.io does not know: it sends another one then."""
    for wait in (0, 5, 20, 60):
        time.sleep(wait + 0.3)
        try:
            request = urllib.request.Request(f"{SITE}/{path}.xml?page={page}", headers={"User-Agent": "Containizer-catalogue"})
            with urllib.request.urlopen(request, timeout=30) as answer:
                if path not in answer.url: return []
                return xml.fromstring(answer.read(5_000_000)).findall("channel/item")
        except urllib.error.HTTPError as error:
            if error.code == 404: return []
            print(path, page, error, file=sys.stderr)
        except (OSError, xml.ParseError) as error:
            print(path, page, error, file=sys.stderr)
    raise SystemExit(f"{path} did not come")


def whole(path, pages):
    items = []
    for page in range(1, pages + 1):
        new = read(path, page)
        items += new
        if len(new) < 36: break
    return items


def clean(text):
    text = "".join(c for c in unicodedata.normalize("NFC", text or "") if unicodedata.category(c) not in ("Cc", "Cf"))
    return re.sub(r"\s+", " ", text).strip()[:90]


def page_of(item):
    link = item.findtext("link") or ""
    return link if re.fullmatch(r"https://[a-z0-9_-]+\.itch\.io/[A-Za-z0-9_-]+", link) else None


def main(target, pages=10):
    here = os.path.dirname(os.path.abspath(__file__))
    games, places = {}, {}
    # Three at a time are no burden for the site.
    with cf.ThreadPoolExecutor(3) as pool:
        lists = dict(zip([*LISTS, *ADULT, *NEVER], pool.map(lambda path: whole(path, pages), [*LISTS, *ADULT, *NEVER])))
    never = {page_of(item) for path in NEVER for item in lists[path]}
    for path in [*LISTS, *ADULT]:
        if path in LISTS and not lists[path]: raise SystemExit(f"{path} is empty")
        for place, item in enumerate(lists[path]):
            page, title = page_of(item), clean(item.findtext("plainTitle"))
            if not page or not title or page in never or item.findtext("platforms/windows") != "yes": continue
            picture = item.findtext("imageurl") or ""
            game = games.setdefault(page, {"title": title, "page": page, "genres": []})
            if re.fullmatch(r"https://img\.itch\.zone/[!-~]+", picture): game["picture"] = picture
            if path in ADULT: game["adult"] = True
            else: game["genres"].append(LISTS[path])
            places[page] = min(places.get(page, place), place)
    if len(games) < (LEAST if pages >= 10 else 1): raise SystemExit(f"only {len(games)} games")
    if os.path.exists(target):
        with open(target, encoding="utf-8") as file: old = len(json.load(file)["games"])
        if len(games) < old * 0.6: raise SystemExit(f"{len(games)} games after {old}")
    with open(os.path.join(here, "checked.json"), encoding="utf-8") as file: checked = json.load(file)
    first = [games.pop(game["page"], {}) | game | {"checked": True} for game in checked]
    # The best of every genre in turn, so that no genre fills the first screens alone.
    rest = sorted(games.values(), key=lambda game: places[game["page"]])
    made = datetime.date.today().isoformat()
    with open(target + ".new", "w", encoding="utf-8") as file:
        json.dump({"made": made, "games": first + rest}, file, ensure_ascii=False, separators=(",", ":"))
    os.replace(target + ".new", target)
    print(len(first), "checked,", len(rest), "others, for adults", sum("adult" in game for game in rest), "-", os.path.getsize(target) // 1000, "KB")


if __name__ == "__main__": main(sys.argv[1], *map(int, sys.argv[2:]))
