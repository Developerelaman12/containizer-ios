#!/usr/bin/env python3
"""serve.py <archive>: a small internet for the walk through the library.

Its pages are built like those of itch.io, with made-up games. The archive comes slowly, so that the walk sees it coming,
and breaks off once in the middle: its address is old by then, as it would be on the real site."""
import http.server, io, json, math, os, struct, sys, time, zipfile, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ADDRESS = "http://127.0.0.1:8123"
TOKEN = "WyJ0b2tlbiJd+/=="


def scene(seed, wide=480, high=270):
    """Hills before an evening sky, other ones for every number."""
    skies = [((22, 18, 58), (240, 120, 110)), ((8, 30, 60), (90, 200, 210)), ((48, 16, 70), (250, 170, 90)), ((14, 40, 44), (230, 220, 150)), ((60, 20, 40), (250, 140, 160))]
    top, low = skies[seed % len(skies)]
    ridges = [[0.45 + 0.13 * layer + 0.05 * math.sin(x / wide * (5 + 3 * layer) + seed * 1.7 + layer) + 0.02 * math.sin(x / wide * 31 + seed * layer) for x in range(wide)] for layer in range(4)]
    sun = (0.25 + 0.5 * (seed * 0.37 % 1), 0.34)
    rows = bytearray()
    for y in range(high):
        rows.append(0)
        for x in range(wide):
            way, layer = y / high, max((n + 1 for n in range(4) if y / high > ridges[n][x]), default=0)
            color = [a + (b - a) * min(way * 1.7, 1) for a, b in zip(top, low)]
            if layer: color = [c * (0.62 - 0.14 * layer) + t * 0.12 for c, t in zip(low, top)]
            elif math.hypot((x / wide - sun[0]) * wide / high, way - sun[1]) < 0.09: color = [255, 240, 214]
            rows += bytes(max(0, min(255, int(c))) for c in color)
    chunk = lambda name, data: struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", wide, high, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(rows), 6)) + chunk(b"IEND", b"")


def larger(path, more=9_000_000):
    """The archive with something in it that cannot be packed."""
    data = io.BytesIO(open(path, "rb").read())
    with zipfile.ZipFile(data, "a") as archive:
        folder = archive.namelist()[0].split("/")[0]
        archive.writestr(folder + "/data/music.pak", os.urandom(more), zipfile.ZIP_STORED)
    return data.getvalue()


def upload(name, size, icon, number=None):
    button = f'<a class="button download_btn" data-upload_id="{number}" href="javascript:void(0);">Download</a>' if number else ""
    return (f'<div class="upload">{button}<div class="info_column"><div class="upload_name"><strong class="name" title="{name}">{name}</strong> <span class="file_size"><span>{size}</span></span> '
            f'<span class="download_platforms"><span class="icon icon-{icon}" aria-hidden="true"></span> </span></div></div></div>')


def page(numbers):
    files = [("Polar-Night-1.2-mac.zip", "9.4 MB", "apple", 11), ("Polar-Night-1.2-windows.zip", "9.1 MB", "windows8", 12), ("Polar-Night-1.1-windows.zip", "8.7 MB", "windows8", 13)]
    shots = "".join(f'<a href="{ADDRESS}/picture/{n}.png" target="_blank"><img src="{ADDRESS}/picture/{n}.png" srcset="{ADDRESS}/picture/{n}.png 1x, {ADDRESS}/picture/{n}.png 2x"></a>' for n in (20, 21, 22, 23, 24))
    text = ("<p>Станция на краю льда. Связь пропала три дня назад, а свет в соседнем доме всё ещё горит.</p><p>Соберите генератор, найдите остальных и доживите до рассвета. На всё один вечер.</p>"
            "<h2>Управление</h2><ul><li>WASD &ndash; идти</li><li>E &ndash; взять</li><li>Shift &ndash; бежать</li></ul><p>Музыка и картинки сделаны нами. Спасибо, что играете&nbsp;&hearts;</p>")
    return (f'<!doctype html><html><head><title>Polar Night by North Lamp</title><meta name="csrf_token" value="{TOKEN}" /></head><body><div class="formatted_description user_formatted">{text}</div>'
            f'<table><tr><td>Author</td><td><a href="{ADDRESS}">North Lamp</a></td></tr></table><div content="4.7" class="star_value" itemprop="ratingValue"></div>'
            f'<div id="upload_list_1" class="upload_list_widget base_widget">{"".join(upload(n, s, i, k if numbers else None) for n, s, i, k in files)}</div><div class="screenshot_list">{shots}</div>'
            '<script>init_ViewGame(1, {"game":{"actual_price":0,"min_price":0}})</script></body></html>')


class Site(http.server.BaseHTTPRequestHandler):
    archive, pictures, old, broken = b"", {}, set(), False

    def give(self, data, kind="text/html; charset=utf-8", status=200, **more):
        self.send_response(status)
        for name, value in {"Content-Type": kind, "Content-Length": len(data), **{k.replace("_", "-"): v for k, v in more.items()}}.items(): self.send_header(name, str(value))
        self.end_headers()
        if self.command != "HEAD": self.wfile.write(data)

    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/catalogue.json": return self.give(open(os.path.join(HERE, "catalogue.json"), "rb").read(), "application/json")
        if path.startswith("/picture/"):
            number = int(path[9:-4])
            if number not in self.pictures: self.pictures[number] = scene(number)
            return self.give(self.pictures[number], "image/png")
        if path.startswith("/file/"): return self.file(path)
        if path == "/comet": return self.give(open(os.path.join(HERE, "polar.html"), "rb").read())
        if path in ("/polar-mac.zip", "/polar-windows.zip"): return self.give(self.archive, "application/zip", Content_Disposition=f'attachment; filename="{path[1:]}"')
        self.give(page("/download/" in path).encode())

    def do_POST(self):
        form = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode()
        if form != "csrf_token=WyJ0b2tlbiJd%2B%2F%3D%3D" and form != "csrf_token=WyJ0b2tlbiJd%2B/%3D%3D": answer = {"errors": ["invalid csrf token"]}
        elif self.path.endswith("/download_url"): answer = {"url": ADDRESS + self.path.replace("download_url", "download/key")}
        elif "/file/12?" in self.path: answer = {"url": f"{ADDRESS}/file/{time.time_ns()}", "external": False}
        else: answer = {"errors": ["no such file"]}
        self.give(json.dumps(answer).encode(), "application/json")

    def file(self, path):
        whole, more = len(self.archive), {"Content_Disposition": 'attachment; filename="Polar-Night-1.2-windows.zip"', "ETag": '"polar"', "Accept_Ranges": "bytes"}
        if path in self.old: return self.give(b"<Error>Request has expired</Error>", "application/xml", 403)
        if self.headers.get("Range") == "bytes=0-7": return self.give(self.archive[:8], "application/zip", 206, Content_Range=f"bytes 0-7/{whole}", **more)
        self.send_response(200)
        for name, value in {"Content-Type": "application/zip", "Content-Length": whole, **{k.replace("_", "-"): v for k, v in more.items()}}.items(): self.send_header(name, str(value))
        self.end_headers()
        steps = 60
        for step in range(steps):
            if step == 12 and not Site.broken:
                Site.broken = True
                self.old.add(path)
                self.close_connection = True
                return self.connection.close()
            self.wfile.write(self.archive[whole * step // steps:whole * (step + 1) // steps])
            time.sleep(0.45)


if __name__ == "__main__":
    Site.archive = larger(sys.argv[1])
    http.server.ThreadingHTTPServer(("127.0.0.1", 8123), Site).serve_forever()
