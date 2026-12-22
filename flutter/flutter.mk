# Make targets for a Flutter project. Include it from the project Makefile after setting SCRIPT_TOOLS:
#   SCRIPT_TOOLS := packages/script-tools
#   include $(SCRIPT_TOOLS)/flutter/flutter.mk
# SCRIPT_TOOLS must be relative to the project root: make cannot handle spaces in paths.
# Flavored targets take the flavor as a suffix (release-ios-dev), so the destination is typed, never defaulted.
# The command names are the shared list in common/COMMANDS.md — the same in every platform's file.
#
# make 3.81, the one macOS ships, takes the FIRST pattern that matches: every specific pattern (release-ios-%,
# deploy-be-%, build-ios-%) sits above the old general names (release-%, deploy-%) at the end of this file.

PLATFORM := Flutter
include $(SCRIPT_TOOLS)/common/commands.mk

FLUTTER_SCRIPTS := $(SCRIPT_TOOLS)/flutter
# Every script finds the project from here, whatever directory make was started in.
export PROJECT_ROOT := $(CURDIR)

.PHONY: setup setup-deep test check-env icon icon-strip

setup: ## Wipe build outputs, then submodules, pub get, codegen, env templates
	@bash $(FLUTTER_SCRIPTS)/set_up.sh

setup-deep: ## setup, plus this project's Xcode DerivedData
	@bash $(FLUTTER_SCRIPTS)/set_up.sh --deep

test: ## Run the tests; TEST=<path> runs one file or folder
	@bash $(FLUTTER_SCRIPTS)/run_tests.sh $(TEST)

run-%: ## Run the app in debug with the flavor's config
	@bash $(FLUTTER_SCRIPTS)/run_app.sh $*

env-%: ## Install the flavor's real config from env_assets/
	@bash $(FLUTTER_SCRIPTS)/prepare_env.sh $*

# An extra after the shared list. The way to check env_assets/ without opening it: no value is ever printed.
check-env: ## Check fastlane.env and every flavor in env_assets/; prints verdicts and fixes, never a value
	@bash $(FLUTTER_SCRIPTS)/check_env.sh

deploy-be-%: ## Install the flavor's config, then deploy its backend (Firebase if any); ONLY=rules|functions
	@bash $(FLUTTER_SCRIPTS)/deploy_backend.sh $* $(ONLY)

release-ios-%: ## Install the flavor's config, build the IPA, upload to TestFlight; NOTE="..." for What to Test
	@bash $(FLUTTER_SCRIPTS)/release_ios.sh $* "$(NOTE)"

release-android-%: ## Install the flavor's config, build the release APK and AAB into Release/
	@bash $(FLUTTER_SCRIPTS)/release_android.sh $*

icon: ## Every launcher and launch screen icon from assets/images/app_icon.png
	@bash $(FLUTTER_SCRIPTS)/generate_app_icon.sh

icon-strip: ## Erase the generator's watermark from the icon artwork, in place
	@bash $(FLUTTER_SCRIPTS)/strip_icon_marker.sh

# Off the shared list (owner's rule: the list stays minimal), still run: docs and the definition of done type them.
.PHONY: gen analyze
gen:
	@bash $(FLUTTER_SCRIPTS)/generate_code.sh
analyze:
	@bash $(FLUTTER_SCRIPTS)/analyze_code.sh

# Old names that still mean one thing, kept working and left out of `make help`.
.PHONY: set-up deep-set-up app-icon app-icon-strip-marker
set-up: setup
deep-set-up: setup-deep
app-icon: icon
app-icon-strip-marker: icon-strip

# The IPA alone, and the upload of one already built: the two halves of release-ios-%, kept for a retry.
build-ios-%:
	@bash $(FLUTTER_SCRIPTS)/build_ipa.sh $*
upload-ios-%:
	@bash $(FLUTTER_SCRIPTS)/upload_ipa.sh $*

.PHONY: run env deploy-be release-ios release-android build-ios upload-ios
run env deploy-be release-ios release-android build-ios upload-ios:
	$(need_flavor)

# Old names that would now be a guess fail loudly with the new one. Last in the file, below every specific
# pattern, so make 3.81 still picks the -ios-, -android- and -be- rules above.
build-ipa-%:
	@echo "error: renamed — make build-ios-$*" >&2; exit 2
upload-ipa-%:
	@echo "error: renamed — make upload-ios-$*" >&2; exit 2
release-%:
	@echo "error: name the platform — make release-ios-$* or release-android-$*; the backend is make deploy-be-$*" >&2; exit 2
deploy-%:
	@bash $(FLUTTER_SCRIPTS)/deploy_backend.sh $* $(ONLY)
