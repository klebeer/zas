import json
import re
from pathlib import Path
from zipfile import ZipFile

expected = {x for x in Path("Rules/domains.txt").read_text().splitlines() if x and not x.startswith("#")}
community = [x for x in Path("Rules/easylist.txt").read_text().splitlines() if not x.startswith("#")]
for browser in ["chrome","firefox"]:
    with ZipFile("dist/"+browser+".zip") as z:
        assert set(z.namelist()) == {"easylist.txt", "manifest.json", "rules.json", "hide.css", "elcomercio.css", "lahora.css", "icon16.png", "icon32.png", "icon48.png", "icon128.png"}
        m = json.loads(z.read("manifest.json"))
        assert m["name"] == "¡Zas!"
        assert m["permissions"] == ["declarativeNetRequest"]
        assert not {"host_permissions", "background", "update_url", "externally_connectable"} & m.keys()
        assert b"url(" not in z.read("hide.css")
        scoped = m["content_scripts"][1]
        assert scoped["matches"] == ["https://*.elcomercio.com/*", "http://*.elcomercio.com/*"]
        assert scoped["css"] == ["elcomercio.css"]
        assert b".layout-rev" not in z.read("hide.css")
        assert all(s in z.read("elcomercio.css") for s in [b"ned-ad", b".layout-ad", b".layout-rev"])
        assert m["content_scripts"][2]["matches"] == ["https://*.lahora.com.ec/*", "http://*.lahora.com.ec/*"]
        assert b".banner-context" in z.read("lahora.css") and b".bannersaas" not in z.read("hide.css")
        for size, file in m["icons"].items():
            assert int.from_bytes(z.read(file)[16:20], "big") == int(size)
        rules = json.loads(z.read("rules.json"))
        assert z.read("easylist.txt") == Path("Rules/easylist.txt").read_bytes()
        chunks = rules[len(expected):]
        assert all(c["condition"]["domainType"] == "thirdParty" for c in chunks)
        assert [d for c in chunks for d in c["condition"]["requestDomains"]] == community
        assert all(r["action"] == {"type":"block"} for r in rules)
        for name, rule in zip(sorted(expected), rules):
            pattern = rule["condition"]["regexFilter"]
            assert re.match(pattern,"https://"+name+"/banner.gif")
            assert not re.match(pattern,"https://"+name+".example/")
            assert not re.match(pattern,"https://news.example/"+name)
safari = json.loads(Path("dist/blockerList.json").read_text())
assert [s["trigger"]["url-filter"] for s in safari[:len(expected)]] == [r["condition"]["regexFilter"] for r in rules[:len(expected)]]
extra = safari[len(expected):-3]
assert len(extra) == len(community)
assert all(r["trigger"]["load-type"] == ["third-party"] for r in extra)
for name, item in list(zip(community, extra))[::500]:
    pattern = item["trigger"]["url-filter"]
    assert re.match(pattern, "https://cdn." + name + "/ad.js")
    assert not re.match(pattern, "https://not" + name + "/ad.js")
    assert not re.match(pattern, "https://news.example/" + name + "/ad.js")
assert safari[-2]["action"]["type"] == "css-display-none"
assert safari[-2]["trigger"]["if-domain"] == ["*elcomercio.com"]
assert {"ned-ad", ".layout-rev", ".layout-ad"} <= set(safari[-2]["action"]["selector"].split(", "))
assert safari[-1]["trigger"]["if-domain"] == ["*lahora.com.ec"]
assert safari[-1]["action"]["selector"] == ".banner-context, .bannersaas"
print("OK · Chrome, Firefox and Safari")
