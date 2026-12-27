import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Scripts"))
import easylist

names = easylist.extract("""! comment
||ad.example.com^
||ad.example.com^
||ad.example.com^$third-party
||only-script.example.com^$script
@@||allowed.example.com^
||bad..example.org^
||-bad.example.org^
||google.com^
||localhost^
||127.0.0.1^
||abc.local^
||internal.test^
||example.org/path
##.some-ad
""")
assert names == ["ad.example.com"]
try:
    easylist.validate(names)
except ValueError:
    pass
else:
    raise AssertionError("Truncated snapshot accepted")
print("EasyList parser and snapshot validation passed")
