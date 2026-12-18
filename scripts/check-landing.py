#!/usr/bin/env python3
"""Fails when the built landing page points at something that is not there.

Reads <out>/index.html and checks every src, srcset, href, poster and data-src / data-light / data-dark value:
a local one must exist in the build output (a directory needs an index.html, a #fragment needs the id), and an
external one must be on the allow list. Runs at the end of scripts/docs-finish.sh, so a 404 cannot ship.

    python3 -I scripts/check-landing.py .artifacts/docs/html [page.html]
"""
import os
import re
import sys
from html.parser import HTMLParser
from urllib.parse import unquote, urlsplit

# External hosts the landing page may use. media.heed.build is deliberately absent: it does not resolve yet.
ALLOWED_HOSTS = {"fonts.googleapis.com", "fonts.gstatic.com", "github.com", "heed.build"}
ATTRS = ("src", "href", "poster", "data-src", "data-light", "data-dark")


class Scan(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.refs = []  # (value, "tag attr")
        self.ids = set()
        self.base = "/"

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if a.get("id"):
            self.ids.add(a["id"])
        if tag == "base" and a.get("href"):
            self.base = a["href"]
        for k in ATTRS:
            if a.get(k):
                self.refs.append((a[k], f"<{tag} {k}>"))
        for k in ("srcset", "imagesrcset"):
            if a.get(k):
                for part in a[k].split(","):
                    if part.strip():
                        self.refs.append((part.strip().split()[0], f"<{tag} {k}>"))
        if a.get("style"):
            for u in re.findall(r"url\(['\"]?([^'\")]+)", a["style"]):
                self.refs.append((u, f"<{tag} style>"))


def main():
    out = sys.argv[1]
    page = sys.argv[2] if len(sys.argv) > 2 else "index.html"
    html = open(os.path.join(out, page), encoding="utf-8").read()
    s = Scan()
    s.feed(html)
    for style in re.findall(r"<style[^>]*>(.*?)</style>", html, flags=re.S):
        for u in re.findall(r"url\(['\"]?([^'\")]+)", style):
            s.refs.append((u, "<style url()>"))
    problems, checked = [], 0
    for value, where in s.refs:
        if value.startswith(("data:", "mailto:", "javascript:", "#svg")) or "{" in value:
            continue
        checked += 1
        parts = urlsplit(value)
        if parts.scheme or value.startswith("//"):
            host = parts.hostname or ""
            if host not in ALLOWED_HOSTS:
                problems.append(f"{where} {value}: external host {host or '?'} is not allowed")
            continue
        if value.startswith("#"):
            if value[1:] and value[1:] not in s.ids:
                problems.append(f"{where} {value}: no element has that id")
            continue
        path = unquote(parts.path)
        rel = path.lstrip("/") if path.startswith("/") else os.path.normpath(os.path.join(s.base.lstrip("/"), path))
        target = os.path.join(out, rel)
        if os.path.isdir(target):
            target = os.path.join(target, "index.html")
        if not os.path.isfile(target):
            problems.append(f"{where} {value}: {os.path.relpath(target, out)} does not exist in {out}")
    if problems:
        print(f"check-landing: {len(problems)} broken reference(s) in {page}:", file=sys.stderr)
        for p in problems:
            print("  " + p, file=sys.stderr)
        sys.exit(1)
    print(f"check-landing: {page}: {checked} references, all present")


if __name__ == "__main__":
    main()
