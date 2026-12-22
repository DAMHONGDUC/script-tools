"""`make check-env` on React Native, Android and iOS. Run from the project root: check_env.py "<flavors>" <platform>.

Owner's rule: nothing here may print a value from env_assets/ (env_checks.py).
"""

import json
import os
import plistlib
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from env_checks import ROOT, FileCheck, check_fastlane, check_flavor_folder, check_signing, is_blank, line_of, load, load_flavor_dotenv, read_text, say

FIREBASE_PAGE = "Download it again: Firebase console => Project settings => Your apps."


def check_xcconfig(flavor):
    """KEY = value lines; Xcode allows a blank one, so it is a warning."""
    check = FileCheck(f"{ROOT}/{flavor}/Config.xcconfig")
    if not os.path.isfile(check.path):
        say("info", f"{check.path}: not there, so {flavor} builds with the project's own settings")
        return
    for line in read_text(check.path).splitlines():
        key, equals, value = line.partition("=")
        if equals and not line.lstrip().startswith("//") and is_blank(value):
            check.warn(f"{key.strip()} is empty", f"Line {line_of(check.path, '^' + key.strip())}: give it its {flavor} value, or delete the line.")
    check.done()


def check_firebase(flavor, name, parse, key):
    """Only when the flavor has the file: nothing outside the build says whether the app needs one."""
    check = FileCheck(f"{ROOT}/{flavor}/{name}")
    if not os.path.isfile(check.path):
        return
    data = load(check, parse, FIREBASE_PAGE)
    if data is None:
        return
    if is_blank(data.get(key)):
        check.bad(f"{key} is not set", FIREBASE_PAGE)
    check.done()


def main():
    flavors, platform = sys.argv[1].split(), sys.argv[2]

    # iOS has a fastlane folder too, but no command reads it until release-ios is written there.
    if platform == "react_native" and os.path.isdir("ios"):
        say("step", "env check — fastlane")
        check_fastlane(match=False)
    for flavor in flavors:
        say("step", f"env check — {flavor}")
        if not check_flavor_folder(flavor):
            continue
        if platform == "android":
            check_signing(flavor, ["app", "."], required=True)
        if platform == "react_native":
            if os.path.isfile(f"{ROOT}/{flavor}/app.env"):
                load_flavor_dotenv(flavor, "app.env", "the app")
            if os.path.isdir("android"):
                check_signing(flavor, ["android/app", "android"], required=False)
        if platform == "ios":
            check_xcconfig(flavor)
            check_firebase(flavor, "GoogleService-Info.plist", plistlib.loads, "PROJECT_ID")
        else:
            check_firebase(flavor, "google-services.json", json.loads, "project_info")
    say("end", "")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        # The type only: a traceback or message could quote a value.
        sys.exit(f"check_env: {type(error).__name__}")
