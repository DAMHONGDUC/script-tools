"""Every simulator, emulator and real device this machine knows. Used by list_devices.sh and lib/device.sh.

devices.py list [ios|android]    the table
devices.py find <id>             one line `kind<TAB>state<TAB>id<TAB>name`; exits 1 when there is none
devices.py ready <ios|android>   the same line for the first device that is ready; exits 1 when there is none
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

SDK = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT") or os.path.expanduser("~/Library/Android/sdk")
TIMEOUT = 20
GROUPS = [("ios-simulator", "iOS simulators"), ("android-emulator", "Android emulators"), ("real", "Real devices")]
READY = ("running", "ready")


class Missing(Exception):
    """A source that cannot be read, with the reason to show in its group."""


def run(*command):
    try:
        done = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL, timeout=TIMEOUT)
    except subprocess.TimeoutExpired:
        raise Missing(f"{os.path.basename(command[0])} did not answer in {TIMEOUT} s")
    except OSError:
        raise Missing(f"{command[0]} is not installed")
    return done.stdout.decode(errors="replace")


def android_tool(name, folder):
    path = shutil.which(name) or os.path.join(SDK, folder, name)
    if not os.path.exists(path):
        raise Missing(f"no {name}: install it in Android Studio => SDK Manager")
    return path


def device(kind, name, system, state, identifier, hint=""):
    return {"kind": kind, "name": name, "os": system, "state": state, "id": identifier, "hint": hint}


def ios_simulators():
    if not shutil.which("xcrun"):
        raise Missing("no Xcode on this machine")
    try:
        runtimes = json.loads(run("xcrun", "simctl", "list", "devices", "available", "-j"))["devices"]
    except ValueError:
        raise Missing("simctl gave no list: open Xcode once")
    found = []
    for runtime, devices in runtimes.items():
        system = re.sub(r"^(\w+)-(\d+)-(\d+).*", r"\1 \2.\3", runtime.rsplit(".", 1)[-1])
        for one in devices:
            found.append(device("ios-simulator", one["name"], system, "running" if one["state"] == "Booted" else "off", one["udid"]))
    return found


def ios_devices():
    if not shutil.which("xcrun"):
        return []
    # devicectl writes its JSON to a file only.
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "devices.json")
        run("xcrun", "devicectl", "list", "devices", "--json-output", path)
        try:
            with open(path, encoding="utf-8") as file:
                devices = json.load(file)["result"]["devices"]
        except (OSError, ValueError, KeyError):
            return []
    found = []
    for one in devices:
        hardware = one.get("hardwareProperties", {})
        # It lists simulators too, and a watch or a TV is no target here.
        if hardware.get("reality") != "physical" or hardware.get("platform") not in ("iOS", "iPadOS"):
            continue
        properties = one.get("deviceProperties", {})
        state = "offline" if one.get("connectionProperties", {}).get("tunnelState") == "unavailable" else "ready"
        found.append(device("ios-device", properties.get("name", "iPhone"), f"iOS {properties.get('osVersionNumber', '?')}", state, hardware.get("udid", "")))
    return found


def android_running():
    """Devices adb sees: running emulators, and real ones."""
    adb = android_tool("adb", "platform-tools")
    found = []
    for line in run(adb, "devices", "-l").splitlines()[1:]:
        match = re.match(r"(\S+)\s+(device|offline|unauthorized)\b(.*)", line)
        if not match:
            continue
        serial, state, rest = match.groups()
        emulator = serial.startswith("emulator-")
        model = re.search(r"model:(\S+)", rest)
        name, system = (model.group(1).replace("_", " ") if model else serial), "-"
        if state == "device":
            level = run(adb, "-s", serial, "shell", "getprop", "ro.build.version.sdk").strip()
            system = f"API {level}" if level else "-"
            if emulator:
                name = (run(adb, "-s", serial, "emu", "avd", "name").splitlines() or [name])[0].strip()
        label = {"device": "running" if emulator else "ready"}.get(state, state)
        hint = "accept the prompt on the phone" if state == "unauthorized" else ""
        found.append(device("android-emulator" if emulator else "android-device", name, system, label, serial, hint))
    return found


def android_avds():
    names = run(android_tool("emulator", "emulator"), "-list-avds").splitlines()
    # The tool prints INFO lines among the names.
    return [device("android-emulator", name, "-", "off", name) for name in names if re.fullmatch(r"[A-Za-z0-9._-]+", name)]


def collect(only=""):
    """All devices, and {group: reason} for the sources that could not be read."""
    sources = {"ios": [(ios_simulators, "ios-simulator"), (ios_devices, "real")],
               "android": [(android_running, "android-emulator"), (android_avds, "android-emulator")]}
    picked = [source for system in sources if only in ("", system) for source in sources[system]]
    found, missing = [], {}
    with ThreadPoolExecutor(len(picked)) as pool:
        for (_, group), future in [(source, pool.submit(source[0])) for source in picked]:
            try:
                found += future.result()
            except Missing as reason:
                missing[group] = str(reason)
    running = {one["name"] for one in found if one["kind"] == "android-emulator" and one["state"] != "off"}
    found = [one for one in found if not (one["kind"] == "android-emulator" and one["state"] == "off" and one["name"] in running)]
    return sorted(found, key=order), missing


def order(one):
    version = [-int(part) for part in re.findall(r"\d+", one["os"])]
    return (one["state"] not in READY, version, one["name"])


def show(only):
    devices, missing = collect(only)
    widths = [max([len(title)] + [len(one[key]) for one in devices]) for key, title in (("name", "NAME"), ("os", "OS"), ("state", "STATE"))]
    row = "  {:<%d}   {:<%d}   {:<%d}   {}" % tuple(widths)
    first = True
    for group, title in GROUPS:
        members = [one for one in devices if one["kind"] == group or (group == "real" and one["kind"].endswith("-device"))]
        if only and group.split("-")[0] not in (only, "real"):
            continue
        print(title if first else f"\n{title}")
        if first:
            print(row.format("NAME", "OS", "STATE", "DEVICE ID"))
        first = False
        for one in members:
            print(row.format(one["name"], one["os"], one["state"], one["id"]) + (f"   {one['hint']}" if one["hint"] else ""))
        if not members:
            print(f"  {missing.get(group, 'none')}")
    ready = next((one for one in devices if one["state"] in READY), devices[0] if devices else None)
    if ready:
        print(f"\nRun on one:  make run-dev DEVICE={ready['id']}")


def tell(one):
    if one is None:
        sys.exit(1)
    print("\t".join((one["kind"], one["state"], one["id"], one["name"])))


def main():
    action, value = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else ""
    if action == "list":
        show(value)
    elif action == "find":
        tell(next((one for one in collect()[0] if value in (one["id"], one["name"])), None))
    elif action == "ready":
        tell(next((one for one in collect(value)[0] if one["state"] in READY), None))


if __name__ == "__main__":
    main()
