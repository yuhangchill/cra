"""Probe the real unavailable-model path and both states of the optional divider button."""
import os
from pathlib import Path
import subprocess

scenarios = Path("Tests/Scenarios")
shots = Path("build/collect-shots").resolve()
if "CRA_TIDY_FAKE_MODEL" in os.environ:
    raise SystemExit("This probe requires real system availability.")

def capture(name, target=""):
    return f"wait 0.5\ncra://debug?windowPicture={shots}/{name}.png{target}\nwait 0.5"

src = (scenarios / "collect-today.scenario").read_text().replace("env CRA_TIDY_FAKE_MODEL=off\n", "")
assert '"setTabsAside":true' in src and '"tidyTabs":true' in src
before, _ = src.split("until-log cra://debug?sidebarHover=1", 1)
# Omit the setting completely, as in an existing profile saved by a previous Cra.
default = before.replace('"setTabsAside":true,', '') + """
cra://debug?sidebarHover=1
wait 0.5
cra://debug?todayClear=default
expect-log today clear default: sidebar=shown
cra://debug?glyphs=DividerRowView
expect-log Cra glyphs DividerRowView:
reject-log folder\\.badge\\.plus
""" + capture("0-default") + """
cra://debug?settingsPane=max
wait 2
cra://debug?maxReason=sequoia
expect-log max reason sequoia: .*Apple Intelligence needs macOS 26 or later
""" + capture("model-availability", "&target=settings") + "\n"
for marker, name in [
    ("expect-log today clear both: sidebar=shown", "1-before"),
    ("expect-log today clear empty: sidebar=no line", "2-naming"),
    ("expect-log folder rename: new name, 2 characters", "3-saved"),
    ("expect-log folder rename: name unchanged", "4-kept"),
]:
    assert src.count(marker) == 1
    src = src.replace(marker, marker + "\n" + capture(name))
failed = []
for variant, case in [("enabled", src), ("default", default)]:
    name = "set-aside-sequoia-" + variant
    assert "CRA_TIDY_FAKE_MODEL" not in case
    (scenarios / (name + ".scenario")).write_text(case)
    if os.environ.get("GENERATE_ONLY") == "1":
        continue
    result = subprocess.run(["scripts/scenario.sh", name])
    if result.returncode or not Path("build/scenarios", name, "cra.log").is_file():
        failed.append(name)
if os.environ.get("GENERATE_ONLY") != "1":
    for shot in ("0-default", "1-before", "2-naming", "3-saved", "4-kept", "model-availability"):
        p = shots / (shot + ".png")
        if not p.is_file() or not p.stat().st_size:
            failed.append(shot)
if failed:
    raise SystemExit("Failed: " + ", ".join(failed))
