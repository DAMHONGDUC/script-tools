"""Prints the ios/fastlane/Fastfile of an app, from what its Xcode project says.

Usage: plutil -convert json -o - <project.pbxproj> | fastfile.py "<flavors>"
Exits 1, naming each setting it could not read, when the project does not say it outright.
"""
import json
import sys

DEFAULT_FLAVORS = ["dev", "prod"]
APP = "com.apple.product-type.application"


def release_settings(objects, owner):
    """The build settings of the Release configuration, or of the first release flavor (Release-prod)."""
    configurations = [objects[key] for key in objects[owner["buildConfigurationList"]]["buildConfigurations"]]
    release = [c for c in configurations if c["name"] == "Release"]
    release = release or [c for c in configurations if c["name"].startswith("Release")]
    return release[0].get("buildSettings", {}) if release else {}


def ships(target):
    """Whether the target is signed into the IPA: the app and its extensions, never a test bundle."""
    kind = target.get("productType", "")
    return kind.startswith(APP) or "extension" in kind


def main():
    flavors = sys.argv[1].split()
    project = json.load(sys.stdin)
    objects = project["objects"]
    root = objects[project["rootObject"]]
    targets = [t for t in (objects[key] for key in root["targets"]) if t["isa"] == "PBXNativeTarget" and ships(t)]
    # The app first: its bundle id is the one every upload uses.
    targets.sort(key=lambda t: (t["productType"] != APP, t["name"] != "Runner"))
    if not targets or targets[0]["productType"] != APP:
        sys.exit("an app target")

    shared = release_settings(objects, root)
    unread, lines, team_id = [], [], ""
    for target in targets:
        name = target["name"]
        settings = {**shared, **release_settings(objects, target)}
        bundle_id = settings.get("PRODUCT_BUNDLE_IDENTIFIER", "")
        entitlements = settings.get("CODE_SIGN_ENTITLEMENTS", "").replace("$(SRCROOT)/", "")
        team_id = team_id or settings.get("DEVELOPMENT_TEAM", "")
        if not bundle_id or "$" in bundle_id:
            unread.append(f"the bundle id of target {name}")
        if "$" in entitlements:
            unread.append(f"the entitlements path of target {name}")
        fields = [f'name: "{name}"', f'bundle_id: "{bundle_id}"']
        if entitlements:
            fields.append(f'entitlements: "{entitlements}"')
        lines.append(f"    {{ {', '.join(fields)} }},")
    if not team_id or "$" in team_id:
        unread.append("the development team")
    if unread:
        sys.exit("\n".join(unread))

    print('import "../../packages/script-tools/flutter/fastlane/Fastfile"\n')
    print(f'sd_ios_app(\n  team_id: "{team_id}",')
    if flavors != DEFAULT_FLAVORS:
        print(f"  flavors: %w[{' '.join(flavors)}],")
    print("  targets: [", *lines, "  ],\n)", sep="\n")


main()
