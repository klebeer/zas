"""Refresh the reviewed EasyList ad-server subset. Only --update uses the network."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
FILE = ROOT / "Rules/easylist.txt"
SOURCE = "easylist/easylist_adservers.txt"
REPO = "easylist/easylist"
MAX_BYTES = 6_000_000
LABEL = r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?"
DOMAIN = re.compile(rf"(?:{LABEL}\.)+(?:[a-z]{{2,63}}|xn--[a-z0-9-]{{2,59}})")
PROTECTED = {"example", "invalid", "test", "local", "localhost", "arpa", "internal",
             "co.uk", "com.ec", "com.au", "co.jp", "apple.com", "github.com",
             "google.com", "bbc.com", "elcomercio.com", "lahora.com.ec"}


def valid(name):
    return (len(name) <= 253 and DOMAIN.fullmatch(name) and name not in PROTECTED
            and name.split(".")[-1] not in PROTECTED)


def extract(text):
    names = set()
    for line in text.splitlines():
        match = re.fullmatch(r"\|\|([a-z0-9.-]+)\^", line)
        if match and valid(match[1]):
            names.add(match[1])
    return sorted(names)


def validate(names):
    if not (25_000 <= len(names) <= 95_000 and names == sorted(set(names))
            and all(valid(name) for name in names)):
        raise ValueError("Unexpected EasyList size, order or domain syntax")


def read():
    lines = FILE.read_text(encoding="utf-8").splitlines()
    names = [line for line in lines if not line.startswith("#")]
    validate(names)
    return names


def download(url, limit):
    request = urllib.request.Request(url, headers={"User-Agent": "Zas-filter-updater"})
    with urllib.request.urlopen(request, timeout=45) as response:
        data = response.read(limit + 1)
    if len(data) > limit:
        raise ValueError("Unexpected response size")
    return data


def update():
    info = download(f"https://api.github.com/repos/{REPO}/commits?path={SOURCE}&per_page=1", 500_000)
    revision = json.loads(info)[0]["sha"]
    if not re.fullmatch("[0-9a-f]{40}", revision):
        raise ValueError("Invalid GitHub commit")
    data = download(f"https://raw.githubusercontent.com/{REPO}/{revision}/{SOURCE}", MAX_BYTES)
    names = extract(data.decode("utf-8"))
    validate(names)
    old = set(read()) if FILE.exists() else set()
    new = set(names)
    print(f"{revision}: {len(names)} domains (+{len(new-old)}, -{len(old-new)})")
    if old == new:
        return
    if old and len(old ^ new) > len(old) // 5:
        raise ValueError("Large upstream change requires manual review")
    header = [
        "# EasyList ad server subset by The EasyList authors (https://easylist.to/)",
        "# CC BY-SA 3.0 https://creativecommons.org/licenses/by-sa/3.0/",
        "# Adapted by ¡Zas! to sorted, unique domains from unconditional ||domain^ rules only.",
        f"# Source https://github.com/{REPO}/blob/{revision}/{SOURCE}",
        f"# Original SHA-256 {hashlib.sha256(data).hexdigest()}",
    ]
    tmp = FILE.with_suffix(".tmp")
    tmp.write_text("\n".join(header + names) + "\n", encoding="utf-8")
    os.replace(tmp, FILE)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--update", action="store_true")
    if parser.parse_args().update:
        update()
    else:
        print(f"Verified {len(read())} bundled EasyList domains")
