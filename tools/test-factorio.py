"""Build a QA snapshot, generate practice saves and run isolated Factorio 2.0.77 checks."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import runpy
import shutil
import subprocess
import tempfile
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent
STEAM = Path.home() / "Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/MacOS/factorio"
NAME = "trainsaver_0.1.2"


def snapshot(dest):
    """Package runtime files from disk, including artwork that may not be in Git yet."""
    info = json.loads((ROOT / "info.json").read_text())
    if NAME != info["name"] + "_" + info["version"]:
        raise SystemExit(f"Expected {NAME}")
    icons = re.findall(r'icon = "__trainsaver__/(graphics/achievement/[^"]+\.png)"',
                       (ROOT / "data.lua").read_text())
    if len(set(icons)) != 18:
        raise SystemExit("Expected 18 distinct local achievement icons in data.lua")
    files = [ROOT / name for name in ["LICENSE", "README.md", "thumbnail.png", "changelog.txt",
                                      "info.json", *icons]]
    for pattern in ("*.lua", "util/*.lua", "locale/*/*.cfg"):
        files.extend(ROOT.glob(pattern))
    with ZipFile(dest, "x") as archive:
        for path in sorted(files):
            entry = ZipInfo(f"{NAME}/{path.relative_to(ROOT).as_posix()}")
            archive.writestr(entry, path.read_bytes(), compress_type=ZIP_DEFLATED)
    print(f"{dest.name}  SHA-256 {hashlib.sha256(dest.read_bytes()).hexdigest()}", flush=True)


def helper(mods, script, prefix=""):
    folder = mods / "ts-qa_0.0.1"
    folder.mkdir()
    (folder / "info.json").write_text(json.dumps({
        "name": "ts-qa", "version": "0.0.1", "author": "QA", "title": "trainsaver test setup",
        "factorio_version": "2.0", "dependencies": ["trainsaver"]}))
    (folder / "control.lua").write_text(prefix + (TOOLS / script).read_text())


def instrument(mods, candidate):
    """Redirect unlock calls through a counter only in a private extracted copy."""
    with ZipFile(candidate) as archive:
        archive.extractall(mods)
    folder = mods / NAME
    shutil.copyfile(TOOLS / "factorio-probe.lua", folder / "qa_probe.lua")
    for source in (folder / "control.lua", folder / "util/cutscene.lua"):
        script = source.read_text().replace("player.unlock_achievement(", "qa_unlock(player, ")
        source.write_text('local qa_unlock = require("qa_probe")\n' + script)


def observe_messages(mods):
    folder = mods / NAME
    shutil.copyfile(TOOLS / "factorio-verbose.lua", folder / "qa_verbose.lua")
    for source in (folder / "control.lua", folder / "util/message.lua", folder / "util/globals.lua"):
        script = source.read_text().replace("game.print(", "qa_print(")
        source.write_text('local qa_print = require("qa_verbose").print\n' + script)
    with (folder / "control.lua").open("a") as control:
        control.write('\nrequire("qa_verbose").bind(toggle_chatty)\n')


def run(args, tmp):
    version = subprocess.check_output([args.factorio, "--version"], text=True).splitlines()[0]
    print(version, flush=True)
    if not re.match(r"Version: 2\.0\.77( |$)", version):
        raise SystemExit("This release test requires Factorio 2.0.77")
    candidate = tmp / f"{NAME}.zip"
    snapshot(candidate)
    previous = tmp / "trainsaver_0.1.1.zip"
    subprocess.run(["git", "archive", "--format=zip", "--prefix=trainsaver_0.1.1/",
                    "-o", previous, "0.1.1"], cwd=ROOT, check=True)
    write = tmp / "write"
    write.mkdir()
    config = tmp / "config.ini"
    config.write_text(f"; version=13\n[path]\nread-data=__PATH__system-read-data__\nwrite-data={write}\n")

    def profile(label, package=candidate, expansion=False, companion=False):
        mods = tmp / label
        mods.mkdir()
        if package:
            shutil.copyfile(package, mods / package.name)
        enabled = {"base": True, "trainsaver": True, "quality": expansion,
                   "elevated-rails": expansion, "space-age": expansion}
        if companion:
            enabled["ts-qa"] = True
        (mods / "mod-list.json").write_text(json.dumps({
            "mods": [{"name": k, "enabled": v} for k, v in enabled.items()]}))
        return mods

    def check(mods, expected, *flags):
        timeout = 1200 if mods.name == "endurance" else 180
        result = subprocess.run([args.factorio, "--config", config, "--mod-directory", mods, *flags],
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=timeout)
        log = result.stdout
        if args.logs:
            (args.logs / f"{mods.name}-{flags[0][2:]}-{Path(flags[1]).stem}.log").write_text(log)
        if result.returncode or any(marker not in log for marker in expected):
            raise SystemExit(f"Failed {flags[0]} {flags[1]} (expected {expected})\n{log}")
        for line in log.splitlines():
            if "TS-QA PASS" in line:
                print(line[line.index("TS-QA PASS"):])

    def benchmark(mods, save, ticks, extra=()):
        check(mods, ["Loading mod trainsaver 0.1.2", "__trainsaver__/control.lua",
                     f"Performed {ticks} updates", *extra],
              "--benchmark", save, "--benchmark-ticks", str(ticks))
        print(f"PASS {save.name}  {ticks} updates", flush=True)

    vanilla = profile("base")
    saves = []
    for n, label in enumerate(("Rail", "Spider", "Away", "Shuttles", "Wagons", "Idle"), 1):
        baseline = n == 1
        mods = profile(label, previous if baseline else candidate, companion=True)
        helper(mods, "factorio-maps.lua", f'local fixture = "{label}"\n')
        shutil.copyfile(TOOLS / "factorio-gardens.lua", mods / "ts-qa_0.0.1/gardens.lua")
        save = tmp / f"TS-0{n}-{label}.zip"
        release = "0.1.1" if baseline else "0.1.2"
        check(mods, [f"Loading mod trainsaver {release}", "TS-QA CREATED " + label, "Done."],
              "--create", save, "--map-gen-seed", "77")
        benchmark(vanilla, save, {"Shuttles": 1800, "Wagons": 2400}.get(label, 120))
        saves.append(save)

    if args.space_age:
        expansion = profile("expansion", expansion=True)
        save = tmp / "space-age.zip"
        check(expansion, ["Loading mod space-age 2.0.77", "Done."], "--create", save, "--map-gen-seed", "77")
        benchmark(expansion, save, 600)

    if args.player_save:
        copy = tmp / "player-copy.zip"
        shutil.copyfile(args.player_save, copy)

        def test(label, fixture, ticks, marker, prefix="", settings="", observe=False, expansion=False):
            mods = profile(label, None if observe else candidate, expansion=expansion, companion=True)
            if observe:
                instrument(mods, candidate)
                if fixture == "signal":
                    observe_messages(mods)
            helper(mods, f"factorio-{fixture}.lua", prefix)
            if settings:
                (mods / "ts-qa_0.0.1/settings-updates.lua").write_text(settings)
            benchmark(mods, copy, ticks, [marker])

        print("Running player fixtures on the candidate ZIP", flush=True)
        test("player", "player", 120, "TS-QA COMPLETE")
        for alternate in ("true", "false"):
            test("loss-" + alternate, "loss", 300, "TS-QA PASS loss and restart",
                 f"local alternate = {alternate}\n")
        for scenario in ("no_schedule", "no_path", "ghost"):
            test(scenario, "wagons", 120 if scenario == "ghost" else 600,
                 f"TS-QA PASS {scenario}", f'local scenario = "{scenario}"\n')
        for scenario in ("editor", "death", "god", "platform"):
            platform = scenario == "platform"
            if not platform or args.space_age:
                test(scenario, "controllers", 1500 if platform else 180,
                     f"TS-QA PASS {scenario}", f'local scenario = "{scenario}"\n', expansion=platform)
        for scenario in ("signal", "station", "driving"):
            test(scenario, "signal", 500, f"TS-QA PASS {scenario}", f'local scenario = "{scenario}"\n',
                 (TOOLS / "factorio-signal-settings.lua").read_text())
        for speed in (0, 360):
            settings = f"""
local d = data.raw["double-setting"]
d["ts-time-wait"].default_value, d["ts-time-wait"].allowed_values = 1, {{1}}
d["ts-transition-speed"].default_value, d["ts-transition-speed"].allowed_values = {speed}, {{{speed}}}
"""
            for kind in ("train", "spider"):
                test(f"timeout-{kind}-{speed}", "timeout", 4100, f"TS-QA PASS timeout {kind} {speed}",
                     f'local speed, kind = {speed}, "{kind}"\n', settings)
        test("progress", "progress", 1060, "TS-QA PASS 1050 visits")
        test("long-haul", "long-haul", 20, "TS-QA PASS long-haul route")

        def rocket_checks(observe):
            for kind, enabled in (("spider", "true"), ("train", "true"), ("train", "false")):
                ticks = 36020 if observe and kind == "spider" else 3000
                label = "observed-" if observe else ""
                test(f"{label}rocket-{kind}-{enabled}", "rocket", ticks,
                     "TS-QA PASS rocket clock" if observe else f"TS-QA PASS rocket scope {enabled} {kind}",
                     f'local enabled, kind = {enabled}, "{kind}"\n',
                     'local s = data.raw["bool-setting"]["ts-secrets"]\n'
                     f's.hidden, s.default_value, s.forced_value = true, {enabled}, {enabled}\n',
                     observe=observe)

        if args.rocket:
            rocket_checks(False)

        print("Observing counters and unlock requests in disposable copies", flush=True)
        test("observed-trains", "progress", 1060, "TS-QA PASS distinct IDs", observe=True)
        test("observed-route", "long-haul", 20, "TS-QA PASS long-haul award", observe=True)
        test("observed-milestones", "milestones", 20, "TS-QA PASS 10/30/60", observe=True)
        test("observed-damage", "player", 120, "TS-QA PASS nonfatal requests", observe=True)
        test("observed-reversal", "wagons", 600, "TS-QA PASS one train ID",
             'local scenario = "no_schedule"\n', observe=True)
        for scenario in ("signal", "station"):
            test("observed-" + scenario, "signal", 500, f"TS-QA PASS silent {scenario}",
                 f'local scenario = "{scenario}"\n', (TOOLS / "factorio-signal-settings.lua").read_text(),
                 observe=True)
        if args.rocket:
            rocket_checks(True)
        if args.migration:
            print("Checking populated upgrade and reload using private loopback saves", flush=True)
            migrate = runpy.run_path(TOOLS / "test-migration.py")["run"]
            migrate(args.factorio, tmp, config, previous, copy, profile, helper, check)
            if args.logs:
                for path in tmp.glob("*-server.log"):
                    shutil.copyfile(path, args.logs / path.name)
        if args.endurance:
            print("Benchmarking five in-game hours without seeding timers", flush=True)
            test("endurance", "endurance", 1080002, "TS-QA PASS five hours",
                 settings='local s = data.raw["double-setting"]["ts-time-wait"]\n'
                          's.default_value, s.allowed_values = 60, {60}\n', observe=True)

    if args.output:
        args.output.mkdir(parents=True, exist_ok=False)
        for file in [candidate, *saves]:
            shutil.copyfile(file, args.output / file.name)
        print(f"QA files in {args.output}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--factorio", type=Path, default=STEAM, help="2.0.77 executable (default macOS Steam)")
    parser.add_argument("--space-age", action="store_true", help="also smoke test with the expansion")
    parser.add_argument("--player-save", type=Path, help="copy a single-player save for additional controller checks")
    parser.add_argument("--rocket", action="store_true", help="test real launches with scope on/off and check streaks in private copies")
    parser.add_argument("--migration", action="store_true", help="persist a populated upgrade via a temporary loopback server")
    parser.add_argument("--endurance", action="store_true", help="benchmark all 1,080,000 active ticks for timed awards")
    parser.add_argument("--logs", type=Path, help="new directory for individual engine logs")
    parser.add_argument("--output", type=Path, help="new directory for the candidate ZIP and generated saves")
    options = parser.parse_args()
    if (options.rocket or options.migration or options.endurance) and not options.player_save:
        parser.error("--rocket, --migration and --endurance require --player-save")
    if options.logs:
        options.logs.mkdir(parents=True, exist_ok=False)
    with tempfile.TemporaryDirectory(prefix="trainsaver-qa-") as directory:
        run(options, Path(directory).resolve())
