"""Check a populated upgrade and a subsequent save/reload through test-factorio.py."""
import json
from pathlib import Path
import secrets
import shutil
import signal
import socket
import subprocess
import time
from zipfile import ZipFile


def instrument(mods, package, script):
    with ZipFile(package) as archive:
        archive.extractall(mods)
    with (mods / package.stem / "control.lua").open("a") as control:
        control.write("\n" + Path(__file__).with_name(script).read_text())


def persist(factorio, tmp, config, mods, original, name, version):
    # Benchmarks skip save requests. Use a private server just long enough to
    # persist the fixture. Factorio can save over its input on shutdown.
    source = tmp / f"{name}-input.zip"
    shutil.copyfile(original, source)
    saved = tmp / "write/saves" / f"{name}.zip"
    saved.parent.mkdir(exist_ok=True)
    settings = tmp / "migration-server.json"
    settings.write_text(json.dumps({
        "name": "TrainSaver QA", "description": "Local migration fixture",
        "visibility": {"public": False, "lan": False, "steam": False},
        "game_password": secrets.token_urlsafe(32), "require_user_verification": False,
        "auto_pause": False, "max_players": 1,
    }))
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as udp:
        udp.bind(("127.0.0.1", 0))
        port = udp.getsockname()[1]
    log = tmp / f"{name}-server.log"
    command = [factorio, "--config", config, "--mod-directory", mods, "--start-server", source,
               "--bind", f"127.0.0.1:{port}", "--server-settings", settings]
    # Keep stdin open until shutdown. Factorio logs EOF as an error even when
    # serving with no console attached.
    with log.open("w") as output, subprocess.Popen(
        command, stdin=subprocess.PIPE, stdout=output, stderr=subprocess.STDOUT
    ) as process:
        try:
            deadline = time.monotonic() + 60
            while process.poll() is None and time.monotonic() < deadline:
                if saved.exists() and "Saving finished" in log.read_text():
                    break
                time.sleep(0.1)
        finally:
            if process.poll() is None:
                process.send_signal(signal.SIGINT)
                try:
                    process.wait(timeout=15)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()
    if (process.returncode or not saved.exists()
            or f"TS-QA populated {version}" not in log.read_text()):
        raise SystemExit(f"Could not seed {version} save\n{log.read_text()}")
    return saved


def run(factorio, tmp, config, previous, copy, profile, helper, check):
    def fixture(label, phase, package, probe=None):
        mods = profile("migration-" + label, None if probe else package, companion=True)
        if probe:
            instrument(mods, package, probe)
        helper(mods, "factorio-migration.lua", f'local phase = "{phase}"\n')
        if phase == "reload":
            # Force a configuration change unrelated to TrainSaver.
            folder = mods / "ts-qa_0.0.1"
            info = json.loads((folder / "info.json").read_text())
            info["version"] = "0.0.2"
            (folder / "info.json").write_text(json.dumps(info))
            folder.rename(mods / "ts-qa_0.0.2")
        return mods

    candidate = tmp / "trainsaver_0.1.2.zip"
    seed = fixture("seed", "seed", previous, "factorio-migration-seed.lua")
    saved = persist(factorio, tmp, config, seed, copy, "ts-migration", "0.1.1")

    # Confirm the saved overrides on 0.1.1, then check the same save on 0.1.2.
    for version, package in (("0.1.1", previous), ("0.1.2", candidate)):
        mods = fixture(version, "verify", package)
        check(mods, [f"Loading mod trainsaver {version}", "Performed 10 updates",
                     f"TS-QA PASS {version} resumed", f"TS-QA PASS {version} timing"],
              "--benchmark", saved, "--benchmark-ticks", "10")

    probe = "factorio-migration-progress.lua"
    upgraded = fixture("update", "update", candidate, probe)
    updated = persist(factorio, tmp, config, upgraded, saved, "ts-updated", "0.1.2")
    for label, script in (("reload", None), ("progress", probe)):
        mods = fixture(label, "reload", candidate, script)
        expected = ["TS-QA PASS reloaded fractional values",
                    "TS-QA PASS reloaded seeded timers" if script else "TS-QA PASS 0.1.2 resumed"]
        ticks = 610 if script else 10
        check(mods, ["Loading mod trainsaver 0.1.2", f"Performed {ticks} updates", *expected],
              "--benchmark", updated, "--benchmark-ticks", str(ticks))
