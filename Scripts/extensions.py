"""Compile local, declarative extensions. No fetching or executable browser code."""
import json
import easylist
from pathlib import Path
import re
import zipfile
import subprocess

root = Path(__file__).resolve().parents[1]
out = root / "dist"
out.mkdir(exist_ok=True)

def write(path, value):
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n")

names = sorted(set(s.strip() for s in (root / "Rules/domains.txt").read_text().splitlines()
                   if s.strip() and not s.startswith("#")))
selectors = (root / "Rules/selectors.txt").read_text().strip().splitlines()
sites = {"elcomercio.com": "elcomercio", "lahora.com.ec": "lahora"}
local = {}
for hostname, stem in sites.items():
    local[hostname] = (root / f"Rules/{stem}.txt").read_text().strip().splitlines()
    assert local[hostname] and all(re.fullmatch(r"\.?[a-z][a-z-]+", s) for s in local[hostname])
assert names and all(re.fullmatch(r"[a-z0-9.-]+", n) for n in names)
assert selectors and not re.search(r"[{}@;\\]|url\s*\(", "".join(selectors), re.I)
rules = []
safari = []
for i, name in enumerate(names, 1):
    pattern = r"^https?://" + name.replace(".", r"\.") + r"[:/]"
    rules.append(dict(id=i, action={"type":"block"}, condition={"regexFilter":pattern,
                  "resourceTypes":["sub_frame","stylesheet","script","image","font","object",
                                   "xmlhttprequest","ping","media","other"]}))
    safari.append({"trigger":{"url-filter":pattern,"resource-type":["image","style-sheet","script",
                   "font","media","raw","popup","svg-document"]},"action":{"type":"block"}})
# Pin community data at build time. Never load third-party scripts or regexes.
community = easylist.read()
for start in range(0, len(community), 500):
    rules.append(dict(id=len(rules)+1, action={"type":"block"}, condition={
        "requestDomains":community[start:start+500], "domainType":"thirdParty",
        "resourceTypes":rules[0]["condition"]["resourceTypes"]}))
for name in community:
    pattern = r"^https?://([a-z0-9.-]+\.)?" + name.replace(".", r"\.") + "[:/]"
    safari.append({"trigger":{"url-filter":pattern, "load-type":["third-party"],
                   "resource-type":safari[0]["trigger"]["resource-type"]},"action":{"type":"block"}})
safari.append({"trigger":{"url-filter":".*"},"action":{"type":"css-display-none",
               "selector":", ".join(selectors)}})
for hostname, scoped in local.items():
    safari.append({"trigger": {"url-filter": ".*", "if-domain": ["*" + hostname]},
                   "action": {"type": "css-display-none", "selector": ", ".join(scoped)}})
(out / "blockerList.json").write_text(json.dumps(safari, separators=(",", ":")) + "\n")
for browser in ["chrome","firefox"]:
    folder = out / browser
    folder.mkdir(exist_ok=True)
    manifest = dict(manifest_version=3, name="¡Zas!", version="0.5.0",
                    description="Block ads and trackers locally. No telemetry.",
                    permissions=["declarativeNetRequest"],
                    declarative_net_request={"rule_resources":[{"id":"local","enabled":True,"path":"rules.json"}]},
                    content_scripts=[{"matches":["https://*/*","http://*/*"], "css":["hide.css"],
                                      "run_at":"document_start","all_frames":True}])
    for hostname, stem in sites.items():
        manifest["content_scripts"].append({
            "matches": [f"https://*.{hostname}/*", f"http://*.{hostname}/*"],
            "css": [stem+".css"], "run_at": "document_start"
        })
        (folder / (stem+".css")).write_text(",\n".join(local[hostname])+" { display: none !important; }\n")
    manifest["icons"] = {}
    for size in [16, 32, 48, 128]:
        icon = f"icon{size}.png"
        subprocess.run(["sips", "-Z", str(size), root / "Assets/Zas.png", "--out", folder / icon],
                       check=True, stdout=subprocess.DEVNULL)
        manifest["icons"][str(size)] = icon
    if browser == "firefox":
        manifest["browser_specific_settings"]={"gecko":{"id":"local@addblocker.invalid",
            "strict_min_version":"140.0","data_collection_permissions":{"required":["none"]}}}
    write(folder / "manifest.json", manifest)
    write(folder / "rules.json", rules)
    (folder / "easylist.txt").write_bytes(easylist.FILE.read_bytes())
    (folder / "hide.css").write_text(",\n".join(selectors)+" { display: none !important; }\n")
    with zipfile.ZipFile(out / (browser+".zip"),"w") as archive:
        for file in ["easylist.txt", "manifest.json", "rules.json", "hide.css", *[s+".css" for s in sites.values()], *manifest["icons"].values()]:
            archive.writestr(zipfile.ZipInfo(file), (folder / file).read_bytes())
print(f"{len(names)} exact and {len(community)} EasyList domains, {len(selectors)} global selectors, {len(sites)} sites, three browsers")
