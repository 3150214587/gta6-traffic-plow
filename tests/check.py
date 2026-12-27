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
ENTRY = "scripts/traffic_plow.luau"
SUITE = "tests/plow.luau"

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
print('PASS: entry, missing module, bad exports and version mismatch')
"""


def check_docs(version):
    svg = ET.parse(ROOT / "docs/controls.svg").getroot()
    labels = {node.text for node in svg.findall(".//{http://www.w3.org/2000/svg}text")}
    if not {"道路清道夫", "ROAD SWEEPER", "+100", "400", "60s BOWLING"} <= labels:
        raise ValueError("Missing reward labels in controls.svg")
    for name in ("README.md", "README.zh-CN.md"):
        doc = (ROOT / name).read_text(encoding="utf-8")
        if f"[TrafficPlow] {version} ready" not in doc:
            raise ValueError(f"{name} has a stale version")
        for target in re.findall(r"\]\(([^#:)]+)\)", doc):
            if not (ROOT / target).is_file():
                raise FileNotFoundError(f"{name} links to {target}")
    print("PASS: controls.svg, local documentation links and versions", flush=True)


def package(stage, directory, version):
    if not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.+-]*", version):
        raise ValueError("Invalid package version")
    files = {name: (stage / name).read_bytes() for name in (ENTRY, CORE, "LICENSE")}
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
        for name in (CORE, ENTRY, SUITE):
            (stage / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, stage / name)
        if args.package_dir:
            shutil.copyfile(ROOT / "LICENSE", stage / "LICENSE")
        entry = (stage / ENTRY).read_text(encoding="utf-8")
        (stage / "tests/boot.luau").write_text(BOOT.replace("__ENTRY__", entry), encoding="utf-8")

        def run(tool, *params):
            print(tool, *params, flush=True)
            subprocess.run([tools[tool], *params], cwd=stage, check=True)

        run("luau-compile", "--null", CORE, ENTRY, SUITE)
        run("luau-analyze", CORE, SUITE)
        run("luau", "tests/boot.luau")
        for flags in ([], ["--codegen"], ["-O2"]):
            run("luau", *flags, SUITE)
        version = re.search(r"local version = '([^']+)'", entry)
        if not version:
            raise ValueError("Missing entry version")
        check_docs(version.group(1))
        if args.package_dir:
            package(stage, args.package_dir, version.group(1))


if __name__ == "__main__":
    main()
