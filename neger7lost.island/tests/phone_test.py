"""No real devices, desktop settings or clipboard needed."""
import os
from pathlib import Path
import runpy
import tempfile

phone = runpy.run_path(str(Path(__file__).resolve().parents[1] / "bin/island-phone"))
enabled = {"phone": True, "other": True}
rings = []
shared = []


def call(path, interface, method, signature, args):
    if method == "deviceNames":
        assert args == (False, True)
        return {"phone": "My Android", "other": "Spare"}
    if method == "devices":
        assert args == (True, True)
        return ["phone"]
    if method == "GetAll":
        assert path.endswith("/phone/battery")
        return {"charge": 84, "isCharging": True}
    if method == "ring":
        rings.append(path)
        return None
    device = path.split("/")[-1]
    assert args[0] == "kdeconnect_clipboard"
    if method == "setPluginEnabled":
        enabled[device] = args[1]
    else:
        assert method in ("isPluginEnabled", "hasPlugin")
        return enabled[device]


with tempfile.TemporaryDirectory() as tmp:
    os.environ["XDG_CONFIG_HOME"] = tmp
    def states(*args):
        return [row["state"] for row in phone["query"](call, list(args))["devices"]]

    initial = phone["query"](call, [])["devices"]
    assert [row["state"] for row in initial] == ["auto", "offline"]
    assert initial[0]["battery"] == 84 and initial[0]["charging"] is True
    assert initial[1]["battery"] is None and initial[1]["charging"] is False
    assert states("pause", "phone") == ["paused", "offline"]
    assert states("enable", "phone") == ["auto", "offline"]
    config = phone["settings"]("phone")
    assert "sendPassword=false" in config.read_text()
    config.write_text("[General]\nautoShare=false\n")
    assert states() == ["manual", "offline"]
    phone["query"](call, ["ring", "phone"])
    assert rings == ["/modules/kdeconnect/devices/phone/findmyphone"]
    sample = Path(tmp) / "note.txt"
    sample.write_text("hello")
    phone["query"](call, ["share", "phone", sample.as_uri()], share_fn=lambda d, p: shared.append((d, p)))
    assert shared == [("phone", str(sample.resolve()))]
    for bad in (["enable", "unknown"], ["ring", "other"], ["share", "phone", "/no/such/file"], ["share", "phone", "https://example.com/a"]):
        try:
            phone["query"](call, bad, share_fn=lambda d, p: shared.append((d, p)))
        except ValueError:
            pass
        else:
            raise AssertionError(f"accepted invalid args: {bad}")
print("ok - phone clipboard, battery, ring and share controls")
