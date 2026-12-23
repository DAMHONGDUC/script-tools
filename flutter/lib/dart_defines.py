"""The keys of a Flutter app's env.json: the ones every app has, then the project's own. Names only, never a value.

A project adds its keys in script-tools.properties: ENV_KEYS=API_URL OTHER_KEY.
Run from the project root: dart_defines.py <flavor> prints a blank env.json; with --missing, the keys the flavor's env.json lacks.
"""

import json
import re
import sys

BASE_KEYS = ["ENV"]


def project_keys():
    """ENV_KEYS of script-tools.properties; none when the project adds none."""
    try:
        with open("script-tools.properties", encoding="utf-8") as file:
            found = re.findall(r"^[ \t]*ENV_KEYS[ \t]*=(.*)$", file.read(), re.MULTILINE)
    except OSError:
        return []
    return found[-1].split() if found else []


def expected_defines():
    """The base keys, then the project's, in the order they are written."""
    return list(dict.fromkeys(BASE_KEYS + project_keys()))


def blank_defines(flavor):
    """Every key blank, but ENV, which holds the flavor."""
    return {key: flavor if key == "ENV" else "" for key in expected_defines()}


def missing_defines(flavor):
    """The keys the flavor's env.json lacks; none when the file cannot be read, which make check-env reports."""
    try:
        with open(f"env_assets/{flavor}/env.json", encoding="utf-8") as file:
            defines = set(json.load(file))
    except (OSError, ValueError, TypeError):
        return []
    return [key for key in expected_defines() if key not in defines]


if __name__ == "__main__":
    if sys.argv[2:] == ["--missing"]:
        print(", ".join(missing_defines(sys.argv[1])))
    else:
        print(json.dumps(blank_defines(sys.argv[1]), indent=2))
