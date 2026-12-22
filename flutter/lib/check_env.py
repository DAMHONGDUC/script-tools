"""The checks behind flutter/check_env.sh. Run from the project root: check_env.py "<flavors>".

Owner's rule: nothing here may print a value from env_assets/. A message names the file, the key and what is
wrong with it; an exception is reported by its type alone, because its text can quote the file.
Every problem and warning comes with its fix. The fix names the line and
what goes there; a value from env_assets/ is pointed at by its own file and line.
"""

import base64
import json
import os
import plistlib
import re
import subprocess
import sys
from xml.parsers import expat
from xml.sax.saxutils import escape

ROOT = "env_assets"
GRADLE_FILES = ["settings.gradle", "settings.gradle.kts", "build.gradle", "build.gradle.kts", "app/build.gradle", "app/build.gradle.kts"]
INFO_PLIST = "ios/Runner/Info.plist"
FIREBASE_PLIST_KEYS = ["API_KEY", "BUNDLE_ID", "GCM_SENDER_ID", "GOOGLE_APP_ID", "PROJECT_ID"]
FASTLANE_KEYS = ["ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_FILEPATH", "MATCH_GIT_URL", "MATCH_PASSWORD"]
GIT_AUTH_KEYS = ["MATCH_GIT_BEARER_AUTHORIZATION", "MATCH_GIT_BASIC_AUTHORIZATION"]
ASC_KEYS_PAGE = "App Store Connect => Users and Access => Integrations => App Store Connect API"


def say(level, message):
    print(f"{level}|{message}")


def report(level, message, fixes):
    """A problem or warning, then how to fix it; a fix opening with a tab is a line to paste."""
    say(level, message)
    for fix in fixes:
        say("paste" if fix.startswith("\t") else "fix", fix)


def line_of(path, pattern):
    """The first line matching the pattern, or 0."""
    for number, line in enumerate(read_text(path).splitlines(), 1):
        if re.search(pattern, line):
            return number
    return 0


def json_line(path, key):
    return line_of(path, rf'"{re.escape(key)}"\s*:')


def plist_lines(path):
    """{top-level key: (line of its <key>, last line of its value)} in file order; empty for a binary plist."""
    found, stack, text = {}, [], []
    current = [None, 0]
    parser = expat.ParserCreate()

    def start(tag, _):
        stack.append(tag)
        if stack == ["plist", "dict", "key"]:
            text.clear()
            current[1] = parser.CurrentLineNumber

    def end(tag):
        if stack == ["plist", "dict", "key"]:
            current[0] = "".join(text)
        elif len(stack) == 3 and current[0] is not None:
            found[current[0]] = (current[1], parser.CurrentLineNumber)
            current[0] = None
        stack.pop()

    parser.StartElementHandler, parser.EndElementHandler, parser.CharacterDataHandler = start, end, text.append
    try:
        with open(path, "rb") as file:
            parser.Parse(file.read(), True)
    except (OSError, expat.ExpatError):
        return {}
    return found


class FileCheck:
    """The verdict on one file: its problems as they are found, or a single ok line when there are none."""

    def __init__(self, path):
        self.path = path
        self.clean = True

    def bad(self, message, *fixes):
        self.clean = False
        report("bad", f"{self.path}: {message}", fixes)

    def warn(self, message, *fixes):
        self.clean = False
        report("warn", f"{self.path}: {message}", fixes)

    def done(self):
        if self.clean:
            say("ok", self.path)


def load(check, parse, restore):
    """The parsed file, or None after reporting why not; `restore` says how to get a good copy."""
    if not os.path.isfile(check.path):
        check.bad("missing", restore)
        return None
    try:
        with open(check.path, "rb") as file:
            data = parse(file.read())
    except Exception as error:
        line = getattr(error, "lineno", 0)
        where = f"Line {line}: correct the syntax there or just above it" if line else "Correct the syntax"
        check.bad(f"cannot be parsed ({type(error).__name__})", f"{where}, or replace the file. {restore}")
        return None
    if not isinstance(data, dict):
        check.bad("must hold an object at the top level", restore)
        return None
    return data


def is_blank(value):
    return value is None or (isinstance(value, str) and not value.strip())


def names(keys):
    return ", ".join(sorted(keys))


def read_text(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as file:
            return file.read()
    except OSError:
        return ""


def load_dotenv(check, restore):
    """KEY=value lines, as the dotenv gem reads the simple ones fastlane needs."""
    if not os.path.isfile(check.path):
        check.bad("missing", restore)
        return None
    try:
        with open(check.path, encoding="utf-8") as file:
            lines = file.read().splitlines()
    except Exception as error:
        check.bad(f"cannot be read ({type(error).__name__})", "Save it as UTF-8 text.")
        return None
    values = {}

    for number, line in enumerate(lines, 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        match = re.match(r"\s*(?:export\s+)?([A-Z][A-Z0-9_]*)\s*=\s*(.*?)\s*$", line)
        # Capitals only: a wrapped secret can end in "=", and its tail must not be printed as a key name.
        if not match:
            check.bad(f"line {number} is not KEY=value", f"Line {number}: write it as KEY=value, the key in capitals; a long value stays on one line.")
            continue
        key, value = match.groups()
        quoted = re.match(r"""(['"])(.*)\1\s*(?:#.*)?$""", value)
        if key in values:
            check.bad(f"{key} is set twice", f"Line {number}: delete it, or delete the earlier {key} line.")
        values[key] = quoted.group(2) if quoted else re.sub(r"\s+#.*$", "", value)

    return values


def dotenv_line(path, key):
    return line_of(path, rf"^\s*(export\s+)?{key}\s*=")


def dotenv_fix(path, key, source):
    """Where a missing KEY=value goes: its own empty line, or a new one at the end."""
    line = dotenv_line(path, key)
    if line:
        return [f"Line {line}: {key} is there but empty, fill in {source}."]
    return [f"Add after line {len(read_text(path).splitlines())} (the last one), with {source}:", f"\t{key}=<value>"]


def check_fastlane():
    check = FileCheck(f"{ROOT}/fastlane.env")
    values = load_dotenv(check, f"Create it with one KEY=value line for each of {', '.join(FASTLANE_KEYS)} and one of {names(GIT_AUTH_KEYS)}.")

    if values is None:
        return
    sources = {
        "ASC_KEY_ID": f"the Key ID column in {ASC_KEYS_PAGE}",
        "ASC_ISSUER_ID": f"the Issuer ID above the key list in {ASC_KEYS_PAGE}",
        "ASC_KEY_FILEPATH": f"the full path of the .p8 file downloaded from {ASC_KEYS_PAGE}",
        "MATCH_GIT_URL": "the https:// URL of the private certificates repository",
        "MATCH_PASSWORD": "the passphrase the certificates repository was encrypted with (your password manager)",
    }
    for key in FASTLANE_KEYS:
        if is_blank(values.get(key)):
            check.bad(f"{key} is not set", *dotenv_fix(check.path, key, sources[key]))

    key_id = values.get("ASC_KEY_ID", "")
    if key_id and not re.fullmatch(r"[A-Z0-9]{10}", key_id):
        check.bad("ASC_KEY_ID is not 10 capital letters and digits", f"Line {dotenv_line(check.path, 'ASC_KEY_ID')}: copy it again from {sources['ASC_KEY_ID']}.")
    issuer = values.get("ASC_ISSUER_ID", "")
    if issuer and not re.fullmatch(r"[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}", issuer):
        check.bad("ASC_ISSUER_ID is not a UUID", f"Line {dotenv_line(check.path, 'ASC_ISSUER_ID')}: copy it again from {sources['ASC_ISSUER_ID']}.")
    if values.get("ASC_KEY_FILEPATH"):
        check_api_key(check, values["ASC_KEY_FILEPATH"])
    check_git_authorization(check, values)
    check.done()


def check_api_key(check, path):
    # The lanes run from ios/, so a relative path starts there.
    path = os.path.join("ios", os.path.expanduser(path))

    if not os.path.isfile(path):
        check.bad("ASC_KEY_FILEPATH points to a file that does not exist", f"Line {dotenv_line(check.path, 'ASC_KEY_FILEPATH')}: set it to where the .p8 is now. Apple lets a key be downloaded once: if it is lost, create a new key and update ASC_KEY_ID too.", f"Page: {ASC_KEYS_PAGE}")
    elif "-----BEGIN PRIVATE KEY-----" not in read_text(path):
        check.bad("ASC_KEY_FILEPATH points to a file that is not a .p8 private key", f"Line {dotenv_line(check.path, 'ASC_KEY_FILEPATH')}: point it at the AuthKey_<Key ID>.p8 file, unmodified.")


def check_git_authorization(check, values):
    basic = "MATCH_GIT_BASIC_AUTHORIZATION"
    source = "the base64 of user:token (a GitHub token that can read the certificates repository)"
    present = [key for key in GIT_AUTH_KEYS if not is_blank(values.get(key))]

    if not present:
        check.bad(f"none of {names(GIT_AUTH_KEYS)} is set", *dotenv_fix(check.path, basic, source))
    elif len(present) == 2:
        check.warn(f"both {names(GIT_AUTH_KEYS)} are set, one is enough", f"Delete line {dotenv_line(check.path, GIT_AUTH_KEYS[0])} or line {dotenv_line(check.path, basic)}.")
    if "MATCH_GIT_BASIC_AUTHORIZATION" in present:
        try:
            valid = b":" in base64.b64decode(values["MATCH_GIT_BASIC_AUTHORIZATION"], validate=True)
        except ValueError:
            valid = False
        if not valid:
            check.bad("MATCH_GIT_BASIC_AUTHORIZATION is not base64 of user:token", f"Line {dotenv_line(check.path, basic)}: replace the value with {source}.")
    url = values.get("MATCH_GIT_URL", "")
    if url and present and not url.startswith("https://"):
        check.bad("MATCH_GIT_URL must start with https:// to be used with a token", f"Line {dotenv_line(check.path, 'MATCH_GIT_URL')}: replace git@github.com:owner/repo.git with https://github.com/owner/repo.git.")


def check_defines(flavor, flavors):
    """The key names of the flavor's env.json, or None when it cannot be read."""
    check = FileCheck(f"{ROOT}/{flavor}/env.json")
    defines = load(check, json.loads, f"Write the dart-defines as one JSON object, e.g. {{\"ENV\": \"{flavor}\"}}.")

    if defines is None:
        return None
    if not defines:
        check.bad("holds no key", f"Add at least {{\"ENV\": \"{flavor}\"}}.")
    for key in sorted(defines):
        if is_blank(defines[key]):
            check.warn(f"{key} is empty", f"Line {json_line(check.path, key)}: give {key} its {flavor} value, or delete it from every flavor.")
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


def check_function_env(flavor):
    if not os.path.isdir("functions"):
        return
    check = FileCheck(f"{ROOT}/{flavor}/function.env")
    values = load_dotenv(check, "Create it with the KEY=value lines functions/ reads; an empty file is fine when it reads none.")

    if values is None:
        return
    for key in sorted(values):
        if is_blank(values[key]):
            check.warn(f"{key} is empty", f"Line {dotenv_line(check.path, key)}: give {key} its {flavor} value, or delete the line.")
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
    check_fastlane()
    for flavor in flavors:
        say("step", f"env check — {flavor}")
        if not os.path.isdir(f"{ROOT}/{flavor}"):
            fix = f"Create {ROOT}/{flavor}/ with env.json and Info.plist (moved there from {flavor}.json and {flavor}-Info.plist on the old layout)."
            report("bad", f"{ROOT}/{flavor}/: missing", [fix])
            continue
        keys = check_defines(flavor, flavors)
        if keys is not None:
            defines[flavor] = keys
        project = firebase_project(flavor)
        check_info_plist(flavor, on_disk, committed)
        check_firebase_alias(flavor, project)
        check_google_service_plist(flavor, project)
        check_google_services_json(flavor, project)
        check_function_env(flavor)
    check_same_defines(defines)
    say("end", "")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        # The type only: a traceback or message could quote a value.
        sys.exit(f"check_env: {type(error).__name__}")
