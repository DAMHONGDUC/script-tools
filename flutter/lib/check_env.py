"""The Flutter side of `make check-env`. Run from the project root: check_env.py "<flavors>".

Owner's rule: nothing here may print a value from env_assets/ (common/lib/env_checks.py).
"""

import json
import os
import plistlib
import re
import subprocess
import sys
from xml.sax.saxutils import escape

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "common", "lib"))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dart_defines import expected_defines
from env_checks import ROOT, FileCheck, check_fastlane, check_flavor_folder, check_signing, check_signing_file, is_blank, json_line, load, load_flavor_dotenv, names, plist_lines, read_text, report, say

GRADLE_FILES = ["settings.gradle", "settings.gradle.kts", "build.gradle", "build.gradle.kts", "app/build.gradle", "app/build.gradle.kts"]
INFO_PLIST = "ios/Runner/Info.plist"
# When it is there, one Android key signs every flavor (make setup-android-keystore).
KEYSTORE = f"{ROOT}/keystore"
FIREBASE_PLIST_KEYS = ["API_KEY", "BUNDLE_ID", "GCM_SENDER_ID", "GOOGLE_APP_ID", "PROJECT_ID"]


def check_defines(flavor, flavors):
    """The key names of the flavor's env.json, or None when it cannot be read."""
    check = FileCheck(f"{ROOT}/{flavor}/env.json")
    defines = load(check, json.loads, f"Write the dart-defines as one JSON object, e.g. {{\"ENV\": \"{flavor}\"}}.")

    if defines is None:
        return None
    if not defines:
        check.bad("holds no key", f"Add at least {{\"ENV\": \"{flavor}\"}}.")
    expected = set(expected_defines())
    if expected - set(defines):
        check.warn(f"lacks {names(expected - set(defines))}; the app gets a blank there", f"Add each with its {flavor} value.")
    for key in sorted(defines):
        if is_blank(defines[key]):
            check.warn(f"{key} is empty", f"Line {json_line(check.path, key)}: give {key} its {flavor} value" + ("." if key in expected else ", or delete it from every flavor."))
        elif isinstance(defines[key], (dict, list)):
            check.bad(f"{key} is nested, a dart-define holds one plain value", f"Line {json_line(check.path, key)}: turn {key} into one string, number or boolean.")
        elif key in ("ENV", "FLAVOR") and defines[key] != flavor and defines[key] in flavors:
            check.bad(f"{key} names another flavor", f"Line {json_line(check.path, key)}: set {key} to \"{flavor}\", and check the other keys: the whole file may be a copy of the other flavor's.")
    check.done()

    return set(defines)


def project_info_plists():
    """The project's Info.plist on disk and as committed: `make env-<flavor>` overwrites the one on disk."""
    on_disk, committed = {}, {}
    if os.path.isfile(INFO_PLIST):
        with open(INFO_PLIST, "rb") as file:
            on_disk = plistlib.load(file)
    show = subprocess.run(["git", "show", f"HEAD:./{INFO_PLIST}"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    if show.returncode == 0:
        committed = plistlib.loads(show.stdout)

    return on_disk, committed


def missing_key_fix(path, key, on_disk):
    """Where the key goes in the flavor's file (below the neighbour it has in the project's) and what to paste."""
    here, project = plist_lines(path), plist_lines(INFO_PLIST)
    order = list(project)
    above = [other for other in order[: order.index(key)] if other in here] if key in project else []
    neighbour = above[-1] if above else (list(here)[-1] if here else None)
    where = f"Add after line {here[neighbour][1]} (the end of {neighbour})" if neighbour else "Add inside the top <dict>"

    # Only this text is printed: iOS shows it to every user. Any other value is pointed at.
    if key.endswith("UsageDescription") and isinstance(on_disk.get(key), str):
        return [f"{where}:", f"\t<key>{key}</key>", f"\t<string>{escape(on_disk[key])}</string>"]
    if key in project:
        return [f"{where}: a copy of lines {project[key][0]}-{project[key][1]} of {INFO_PLIST}."]
    return [f"{where}: a copy of {key} from the committed file (git show HEAD:{INFO_PLIST}), or commit its removal."]


def check_info_plist(flavor, on_disk, committed):
    check = FileCheck(f"{ROOT}/{flavor}/Info.plist")
    restore = f"Start from the project's: cp {INFO_PLIST} {check.path}, then set what differs in {flavor}."
    plist = load(check, plistlib.loads, restore)

    if plist is None:
        return
    for key in sorted((set(on_disk) | set(committed)) - set(plist)):
        fixes = missing_key_fix(check.path, key, on_disk)
        check.bad(f"lacks {key}, which {INFO_PLIST} has; the next env-{flavor} would drop it", *fixes)
    for key in sorted(plist):
        if key.endswith("UsageDescription") and is_blank(plist[key]):
            check.bad(f"{key} is empty", f"Line {plist_lines(check.path).get(key, (0, 0))[1]}: write the sentence iOS shows when it asks for this permission.")
    check.done()


def firebase_project(flavor):
    """The project .firebaserc gives this flavor, or None when it gives none."""
    if not os.path.isfile(".firebaserc"):
        return None
    try:
        return json.loads(read_text(".firebaserc")).get("projects", {}).get(flavor) or None
    except Exception:
        return None


def optional_file(flavor, name, required):
    """The check for a Firebase file, or None when the app does not need it and has none."""
    path = f"{ROOT}/{flavor}/{name}"
    stem, extension = os.path.splitext(name)
    folder = os.listdir(f"{ROOT}/{flavor}")

    if name not in folder:
        # A second download is saved as "GoogleService-Info (1).plist", which nothing reads.
        if any(other.startswith(stem) and other.endswith(extension) for other in folder):
            report("bad", f"{path}: missing, but a file with a similar name is there", [f"Rename that file to exactly {name}; with several downloads, keep the newest."])
            return None
        if not required:
            say("info", f"{path}: not there, and nothing in this app needs it")
            return None

    return FileCheck(path)


def url_scheme_fix(flavor):
    """Where the Google URL scheme goes; its value is pointed at, never printed."""
    info, google = f"{ROOT}/{flavor}/Info.plist", f"{ROOT}/{flavor}/GoogleService-Info.plist"
    here = plist_lines(info)
    value_line = plist_lines(google).get("REVERSED_CLIENT_ID", (0, 0))[1]
    source = f"Replace REVERSED_CLIENT_ID with the text on line {value_line} of {google}."
    entry = ["<dict>", "\t<key>CFBundleURLSchemes</key>", "\t<array>", "\t\t<string>REVERSED_CLIENT_ID</string>", "\t</array>", "</dict>"]

    if "CFBundleURLTypes" in here:
        line = here["CFBundleURLTypes"][1]
        return [f"{info}: add just above line {line} (the </array> closing CFBundleURLTypes):", *["\t\t" + text for text in entry], source]
    where = f"add after line {list(here.values())[-1][1]} (the last key)" if here else "add inside the top <dict>"
    block = ["\t<key>CFBundleURLTypes</key>", "\t<array>", *["\t\t" + text for text in entry], "\t</array>"]
    return [f"{info}: {where}:", *block, source]


def check_google_service_plist(flavor, project):
    download = f"Download it again: Firebase console => the {flavor} project => Project settings => Your apps => the iOS app."
    check = optional_file(flavor, "GoogleService-Info.plist", project is not None)
    plist = load(check, plistlib.loads, download) if check else None

    if plist is None:
        return
    for key in FIREBASE_PLIST_KEYS:
        if is_blank(plist.get(key)):
            check.bad(f"{key} is not set", download)
    if project is not None and plist.get("PROJECT_ID") != project:
        check.bad(f"PROJECT_ID is not the {flavor} project in .firebaserc", download, "If the file is right, correct the alias in .firebaserc instead.")
    bundle_ids = re.findall(r'PRODUCT_BUNDLE_IDENTIFIER = "?([^";]+)"?;', read_text("ios/Runner.xcodeproj/project.pbxproj"))
    if plist.get("BUNDLE_ID") and bundle_ids and plist["BUNDLE_ID"] not in bundle_ids:
        check.bad("BUNDLE_ID is not a bundle id of this Xcode project", f"In that Firebase project add an iOS app with the bundle id {bundle_ids[0]}, then use its file.")

    scheme = plist.get("REVERSED_CLIENT_ID")
    if is_blank(scheme):
        check.warn("no REVERSED_CLIENT_ID, which Google sign-in needs", "Firebase console => Authentication => Sign-in method => enable Google.", download)
    elif scheme not in read_text(f"{ROOT}/{flavor}/Info.plist"):
        # The release lane refuses this too, once .firebaserc exists.
        tell = check.bad if project is not None else check.warn
        tell("REVERSED_CLIENT_ID is not a URL scheme in the flavor's Info.plist, so Google sign-in never returns", *url_scheme_fix(flavor))
    check.done()


def android_reads_it():
    """Only the google-services Gradle plugin reads google-services.json."""
    return any("com.google.gms.google-services" in read_text(f"android/{name}") for name in GRADLE_FILES)


def check_firebase_alias(flavor, project):
    """A flavor .firebaserc does not name builds without Firebase, which a forgotten alias would do unnoticed."""
    if project is not None or not os.path.isfile(".firebaserc"):
        return
    if os.path.isfile(f"{ROOT}/{flavor}/GoogleService-Info.plist"):
        fix = f'In "projects" add "{flavor}": "<the PROJECT_ID in {ROOT}/{flavor}/GoogleService-Info.plist>".'
        report("bad", f".firebaserc: no {flavor} alias, but {flavor} has a GoogleService-Info.plist", [fix])
    else:
        say("info", f".firebaserc: no {flavor} alias, so {flavor} builds without a Firebase project")


def check_google_services_json(flavor, project):
    download = f"Download it again: Firebase console => the {flavor} project => Project settings => Your apps => the Android app."
    check = optional_file(flavor, "google-services.json", project is not None and android_reads_it())
    services = load(check, json.loads, download) if check else None

    if services is None:
        return
    try:
        project_id = services["project_info"]["project_id"]
        packages = [client["client_info"]["android_client_info"]["package_name"] for client in services["client"]]
    except (KeyError, TypeError):
        check.bad("lacks project_info.project_id or a client's package_name", download)
        return
    if project is not None and project_id != project:
        check.bad(f"project_id is not the {flavor} project in .firebaserc", download, "If the file is right, correct the alias in .firebaserc instead.")
    gradle = read_text("android/app/build.gradle.kts") + read_text("android/app/build.gradle")
    application_id = re.search(r"""applicationId\s*=?\s*["']([^"']+)["']""", gradle)
    if application_id and not any(package.startswith(application_id.group(1)) for package in packages):
        check.bad("no client is registered for this app's applicationId", f"In that Firebase project add an Android app named {application_id.group(1)}, then use its file.")
    check.done()


def check_same_defines(defines):
    """A key one flavor has and another lacks is empty in that other build."""
    every = set().union(*defines.values()) if defines else set()

    for flavor, keys in defines.items():
        if every - keys:
            path = f"{ROOT}/{flavor}/env.json"
            last = max((json_line(path, key) for key in keys), default=0)
            lines = [f'\t"{key}": "<{flavor} value>"' for key in sorted(every - keys)]
            where = f"Add after line {last}, with a comma at the end of every line but the last key's:"
            report("bad", f"{path}: lacks {names(every - keys)}, which another flavor has", [where, *lines])


def main():
    flavors = sys.argv[1].split()
    on_disk, committed = project_info_plists()
    defines = {}

    say("step", "env check — fastlane")
    check_fastlane(match=True)
    if os.path.isdir(KEYSTORE):
        say("step", "env check — keystore")
        check_signing_file(f"{KEYSTORE}/key.properties", ["android"], "Copy the folder from your backup, or make new keys: make setup-android-keystore.")
    for flavor in flavors:
        say("step", f"env check — {flavor}")
        if not check_flavor_folder(flavor):
            continue
        keys = check_defines(flavor, flavors)
        if keys is not None:
            defines[flavor] = keys
        project = firebase_project(flavor)
        check_info_plist(flavor, on_disk, committed)
        check_firebase_alias(flavor, project)
        check_google_service_plist(flavor, project)
        check_google_services_json(flavor, project)
        if os.path.isdir("functions"):
            load_flavor_dotenv(flavor, "function.env", "functions/")
        if os.path.isdir("android") and not os.path.isdir(KEYSTORE):
            check_signing(flavor, ["android/app", "android"], required=False)
    check_same_defines(defines)
    say("end", "")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        # The type only: a traceback or message could quote a value.
        sys.exit(f"check_env: {type(error).__name__}")
