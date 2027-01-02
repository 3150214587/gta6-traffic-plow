"""Run from any checkout path with Python 3 and the three Luau CLI tools."""

import argparse
import hashlib
import re
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from io import BytesIO
from pathlib import Path
from zipfile import ZipFile, ZipInfo


ROOT = Path(__file__).resolve().parents[1]
CORE = "scripts/lib/traffic_plow_core.luau"
FONT = "scripts/lib/traffic_plow_font.luau"
ENTRY = "scripts/traffic_plow.luau"
SHEET = "scripts/traffic_plow/hud.png"
SUITE = "tests/plow.luau"
SDK_TEST = "tests/strength.test.luau"

# Give the real entry script the two globals VISE normally supplies.
BOOT = """local function boot(vise, require)
__ENTRY__
end
local core = require('../scripts/lib/traffic_plow_core')
local last, ticks, hud = '', 0, 0
local api = {
    log=function(message) last=message end,
    storage={get=function() return nil end}, native={},
    on_tick=function(fn) assert(type(fn)=='function'); ticks+=1 end,
    ui={on_hud=function(fn) assert(type(fn)=='function'); hud+=1 end},
}
boot(api, function() error('missing') end)
assert(last:find('Cannot load',1,true))
for _,bad in ipairs({false, {}, {VERSION=core.VERSION},
    {VERSION='old',start=function() error('started old core') end}}) do
    last=''
    boot(api, function() return bad end)
    assert(last:find('Core version mismatch',1,true))
end
assert(ticks==0 and hud==0)
boot(api, function(name) assert(name=='traffic_plow_core'); return core end)
assert(ticks==1 and hud==1 and last:find(core.VERSION..' ready',1,true))
local font = require('../scripts/lib/traffic_plow_font')
assert(font.version==core.VERSION)
api.ui.canvas_create=function() end
for _,asset in ipairs({false, {version='old'},font}) do
    local loaded=false
    boot(api,function(name)
        if name=='traffic_plow_core' then
            return {VERSION=core.VERSION,start=function(_,opts)
                loaded=true
                assert(opts.font==(if asset==font then font else nil))
            end}
        end
        assert(name=='traffic_plow_font')
        if not asset then error('missing') end
        return asset
    end)
    assert(loaded)
end
print('PASS: entry, missing module, bad exports and version mismatch')
"""


def check_docs(version, core):
    svg = ET.parse(ROOT / "docs/controls.svg").getroot()
    labels = {node.text for node in svg.findall(".//{http://www.w3.org/2000/svg}text")}
    if not {"道路清道夫", "ROAD SWEEPER", "+100", "400", "60s BOWLING"} <= labels:
        raise ValueError("Missing reward labels in controls.svg")
    # The player guides expose the same ten strength levels as the core.
    columns = []
    for field in ("forward", "rebound", "sideways", "upward"):
        array = re.search(rf"^local {field} = \{{([^}}]+)\}}", core, re.MULTILINE)
        if not array:
            raise ValueError(f"Cannot read {field} levels from the core")
        columns.append([float(value) for value in array[1].split(",")])
    if any(len(col) != 10 for col in columns):
        raise ValueError("Expected ten strength levels")
    expected = [(i, *row) for i, row in enumerate(zip(*columns), 1)]
    for name in ("README.md", "README.zh-CN.md"):
        doc = (ROOT / name).read_text(encoding="utf-8")
        if f"[TrafficPlow] {version} ready" not in doc or f"Traffic-Plow-{version}.zip" not in doc:
            raise ValueError(f"{name} has a stale version")
        rows = re.findall(r"^\|((?:\s*\d+(?:\.\d+)?\s*\|){5})$", doc, re.MULTILINE)
        levels = [tuple(map(float, row.split("|")[:-1])) for row in rows]
        if levels != expected:
            raise ValueError(f"{name} strength table differs from the core")
        # The linked section titles use only letters and spaces in both guides.
        anchors = {title.lower().replace(" ", "-") for title in re.findall(r"^## (.+)$", doc, re.MULTILINE)}
        for anchor in re.findall(r"\]\(#([^)]+)\)", doc):
            if anchor not in anchors:
                raise ValueError(f"{name} links to missing section #{anchor}")
        for target in re.findall(r"\]\(([^#:)]+)\)", doc):
            if not (ROOT / target).is_file():
                raise FileNotFoundError(f"{name} links to {target}")
    print("PASS: controls.svg, links, headings, strength tables and package versions", flush=True)


def package(stage, directory, version):
    if not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.+-]*", version):
        raise ValueError("Invalid package version")
    files = {name: (stage / name).read_bytes() for name in (ENTRY, CORE, FONT, SHEET, "LICENSE")}
    data = BytesIO()
    with ZipFile(data, "w") as archive:
        for name, content in files.items():
            # Fixed timestamp, permissions and stored bytes across hosts and zlib versions.
            info = ZipInfo(name)
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            archive.writestr(info, content)
    with ZipFile(data) as archive:
        if archive.namelist() != list(files) or any(archive.read(k) != v for k, v in files.items()):
            raise ValueError("ZIP does not match the tested files")

    payload = data.getvalue()
    directory.mkdir(parents=True, exist_ok=True)
    target = directory / f"Traffic-Plow-{version}.zip"
    try:
        with target.open("xb") as output:
            output.write(payload)
    except FileExistsError:
        if target.read_bytes() != payload:
            raise FileExistsError(f"Refusing to overwrite a different package at {target}") from None
    print(f"PASS: {target}  SHA-256 {hashlib.sha256(payload).hexdigest()}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bin-dir", type=Path, help="Luau tools folder if not on PATH")
    parser.add_argument("--package-dir", type=Path, help="Write an install ZIP here after all checks pass")
    args = parser.parse_args()
    tools = {}
    for name in ("luau", "luau-compile", "luau-analyze"):
        path = shutil.which(name, path=str(args.bin_dir) if args.bin_dir else None)
        if not path:
            parser.error(f"Cannot find {name}. Supply --bin-dir or add it to PATH.")
        tools[name] = Path(path).resolve()

    # Some Windows CLI builds cannot resolve require() from a Unicode cwd.
    # Keep the original layout and bytes, including the suite's real require().
    with tempfile.TemporaryDirectory(prefix="traffic-plow-") as temp:
        stage = Path(temp)
        for name in (CORE, ENTRY, SUITE, SDK_TEST, SHEET, FONT):
            (stage / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, stage / name)
            if name.endswith(".luau") and (stage / name).stat().st_size > 256 * 1024:
                raise ValueError(f"{name} exceeds the VISE default source size limit")
        sheet = (stage / SHEET).read_bytes()
        if sheet[:8] != b'\x89PNG\r\n\x1a\n' or sheet[16:26] != bytes.fromhex('00000800 00000800 0806'):
            raise ValueError('Expected a 2048 x 2048 RGBA HUD sheet')
        if args.package_dir:
            shutil.copyfile(ROOT / "LICENSE", stage / "LICENSE")
        entry = (stage / ENTRY).read_text(encoding="utf-8")
        (stage / "tests/boot.luau").write_text(BOOT.replace("__ENTRY__", entry), encoding="utf-8")

        def run(tool, *params):
            print(tool, *params, flush=True)
            subprocess.run([tools[tool], *params], cwd=stage, check=True)

        run("luau-compile", "--null", CORE, ENTRY, FONT, SUITE, SDK_TEST)
        run("luau-analyze", CORE, FONT, SUITE, SDK_TEST)
        run("luau", "tests/boot.luau")
        for flags in ([], ["--codegen"], ["-O2"]):
            run("luau", *flags, SUITE)
        version = re.search(r"local version = '([^']+)'", entry)
        if not version:
            raise ValueError("Missing entry version")
        check_docs(version.group(1), (stage / CORE).read_text(encoding="utf-8"))
        if args.package_dir:
            package(stage, args.package_dir, version.group(1))


if __name__ == "__main__":
    main()
