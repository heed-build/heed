#!/usr/bin/env python3
"""Fails when the built landing page points at something that is not there.

Reads the landing pages (<out>/index.html and <out>/features/**/index.html, or the one given) and checks every src, srcset, href, poster and data-src / data-light / data-dark value:
a local one must exist in the build output (a directory needs an index.html, a #fragment needs the id), and an
external one must be on the allow list. Runs at the end of scripts/docs-finish.sh, so a 404 cannot ship.

    python3 -I scripts/check-landing.py .artifacts/docs/html [page.html ...]
"""
import os
import re
import sys
from html.parser import HTMLParser
from urllib.parse import unquote, urlsplit

# External hosts the landing pages may use: links to GitHub and to the site itself, nothing that loads. No font host:
# the fonts are self-hosted. media.heed.build is deliberately absent: it does not resolve yet.
ALLOWED_HOSTS = {"github.com", "heed.build"}
ATTRS = ("src", "href", "poster", "data-src", "data-light", "data-dark")


class Scan(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.refs = []  # (value, "tag attr")
        self.ids = set()
        self.base = None  # None: no <base>, so a relative reference resolves against the page's own directory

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


def check(out, page, html, base_dir, problems, ids_of=None):
    """Checks the references of one HTML or CSS text; returns how many it looked at."""
    s = Scan()
    s.feed(html)
    for style in re.findall(r"<style[^>]*>(.*?)</style>", html, flags=re.S):
        for u in re.findall(r"url\(['\"]?([^'\")]+)", style):
            s.refs.append((u, "<style url()>"))
    checked = 0
    for value, where in s.refs:
        if value.startswith(("data:", "mailto:", "javascript:", "#svg")) or "{" in value:
            continue
        checked += 1
        parts = urlsplit(value)
        if parts.scheme or value.startswith("//"):
            host = parts.hostname or ""
            if host not in ALLOWED_HOSTS:
                problems.append(f"{page}: {where} {value}: external host {host or '?'} is not allowed")
            continue
        if value.startswith("#"):
            if value[1:] and value[1:] not in s.ids:
                problems.append(f"{page}: {where} {value}: no element has that id")
            continue
        path = unquote(parts.path)
        if path.startswith("/"):
            rel = path.lstrip("/")
        else:
            rel = os.path.normpath(os.path.join((s.base or base_dir).lstrip("/"), path))
        target = os.path.join(out, rel)
        if os.path.isdir(target):
            target = os.path.join(target, "index.html")
        if not os.path.isfile(target):
            problems.append(f"{page}: {where} {value}: {os.path.relpath(target, out)} does not exist in {out}")
        elif parts.fragment and target.endswith(".html"):
            ids = Scan()
            ids.feed(open(target, encoding="utf-8").read())
            if parts.fragment not in ids.ids:
                problems.append(f"{page}: {where} {value}: {os.path.relpath(target, out)} has no id {parts.fragment}")
    return checked


def check_css(out, css, problems):
    """The url() references of a stylesheet resolve against the stylesheet's directory."""
    text = open(os.path.join(out, css), encoding="utf-8").read()
    n = 0
    for u in re.findall(r"url\(['\"]?([^'\")]+)", text):
        if u.startswith("data:"):
            continue
        n += 1
        target = os.path.normpath(os.path.join(out, os.path.dirname(css), unquote(urlsplit(u).path)))
        if not os.path.isfile(target):
            problems.append(f"{css}: url({u}): {os.path.relpath(target, out)} does not exist")
    return n


def main():
    out = sys.argv[1]
    pages = sys.argv[2:]
    if not pages:
        pages = ["index.html"]
        for root, _, files in os.walk(os.path.join(out, "features")):
            if "index.html" in files:
                pages.append(os.path.relpath(os.path.join(root, "index.html"), out))
        pages.sort()
    problems, total = [], 0
    for page in pages:
        html = open(os.path.join(out, page), encoding="utf-8").read()
        total += check(out, page, html, os.path.dirname(page), problems)
    total += check_css(out, "landing/style.css", problems)
    if problems:
        print(f"check-landing: {len(problems)} broken reference(s):", file=sys.stderr)
        for p in problems:
            print("  " + p, file=sys.stderr)
        sys.exit(1)
    print(f"check-landing: {len(pages)} pages and the stylesheet: {total} references, all present")


if __name__ == "__main__":
    main()
