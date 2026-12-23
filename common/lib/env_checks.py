"""What every platform's env check shares: the report lines, the parsers, the fastlane and signing checks.

Owner's rule: nothing here may print a value from env_assets/. A message names the file, the key and what is
wrong with it; an exception is reported by its type alone, because its text can quote the file.
Every problem and warning comes with its fix. The fix names the line and
what goes there; a value from env_assets/ is pointed at by its own file and line.
"""

import base64
import os
import re
from xml.parsers import expat

ROOT = "env_assets"
ASC_KEYS = ["ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_FILEPATH"]
MATCH_KEYS = ["MATCH_GIT_URL", "MATCH_PASSWORD"]
GIT_AUTH_KEYS = ["MATCH_GIT_BEARER_AUTHORIZATION", "MATCH_GIT_BASIC_AUTHORIZATION"]
SIGNING_KEYS = ["storeFile", "storePassword", "keyAlias", "keyPassword"]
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


def check_fastlane(match):
    """The credentials every flavor shares; `match` when the lanes keep certificates in a git repository."""
    check = FileCheck(f"{ROOT}/fastlane/fastlane.env")
    keys = ASC_KEYS + (MATCH_KEYS if match else [])
    also = f" and one of {names(GIT_AUTH_KEYS)}" if match else ""
    values = load_dotenv(check, f"Create it with one KEY=value line for each of {', '.join(keys)}{also}: make setup-env lays it down blank.")

    if values is None:
        return
    sources = {
        "ASC_KEY_ID": f"the Key ID column in {ASC_KEYS_PAGE}",
        "ASC_ISSUER_ID": f"the Issuer ID above the key list in {ASC_KEYS_PAGE}",
        "ASC_KEY_FILEPATH": f"../{ROOT}/fastlane/ and the name of the .p8 file downloaded from {ASC_KEYS_PAGE}",
        "MATCH_GIT_URL": "the https:// URL of the private certificates repository",
        "MATCH_PASSWORD": "the passphrase the certificates repository was encrypted with (your password manager)",
    }
    for key in keys:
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
    if match:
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


def load_properties(check, restore):
    """key=value lines, as java.util.Properties reads the simple ones a signing file needs."""
    if not os.path.isfile(check.path):
        check.bad("missing", restore)
        return None
    values = {}
    for number, line in enumerate(read_text(check.path).splitlines(), 1):
        if not line.strip() or line.lstrip().startswith(("#", "!")):
            continue
        match = re.match(r"\s*([A-Za-z][A-Za-z0-9_.]*)\s*[=:]\s*(.*?)\s*$", line)
        if not match:
            check.bad(f"line {number} is not key=value", f"Line {number}: write it as key=value.")
            continue
        values[match.group(1)] = match.group(2)
    return values


def check_signing(flavor, folders, required):
    """The upload key's settings of one flavor. `folders` are where a Gradle file may resolve storeFile from."""
    path = f"{ROOT}/{flavor}/key.properties"
    if not required and not os.path.isfile(path):
        say("info", f"{path}: not there, so the {flavor} Android release is signed the way Gradle does without it")
        return
    check_signing_file(path, folders, f"Create it with one key=value line for each of {', '.join(SIGNING_KEYS)}: make setup-env lays it down blank.")


def check_signing_file(path, folders, restore):
    """The four settings are there and storeFile leads to a key."""
    check = FileCheck(path)
    values = load_properties(check, restore)

    if values is None:
        return
    for key in SIGNING_KEYS:
        if is_blank(values.get(key)):
            line = line_of(check.path, rf"^\s*{key}\s*[=:]")
            check.bad(f"{key} is not set", f"Line {line}: fill it in." if line else f"Add a line {key}=<value>.")
    store = values.get("storeFile")
    if store and not any(os.path.isfile(os.path.join(folder, os.path.expanduser(store))) for folder in folders):
        check.bad("storeFile points to a file that does not exist", f"Line {line_of(check.path, r'^\s*storeFile')}: write the path of the .jks from the folder of the Gradle file that reads it. The key belongs in {os.path.dirname(path)}/.")
    check.done()


def check_flavor_folder(flavor):
    if os.path.isdir(f"{ROOT}/{flavor}"):
        return True
    report("bad", f"{ROOT}/{flavor}/: missing", ["make setup-env creates it with blank templates; copy the real files from your backup."])
    return False


def load_flavor_dotenv(flavor, name, reader):
    """An optional KEY=value file; blank keys are named."""
    check = FileCheck(f"{ROOT}/{flavor}/{name}")
    values = load_dotenv(check, f"Create it with the KEY=value lines {reader} reads; an empty file is fine when it reads none.")

    if values is None:
        return
    for key in sorted(values):
        if is_blank(values[key]):
            check.warn(f"{key} is empty", f"Line {dotenv_line(check.path, key)}: give {key} its {flavor} value, or delete the line.")
    check.done()
