# The command frame: every command every project has, and the only file that defines one.
#
# A project Makefile sets PLATFORM and SCRIPT_TOOLS, then includes this file (README.md). Each command goes to
# common/run_command.sh, which checks it and starts the script <platform>/commands.conf names for it.
#
# The text after `##` is read by help.sh and run_command.sh: group | what it does | options. `ONLY=a|b` there is the
# list of values accepted, and a bare word one that may follow the command: `make release-ios-prod testflight`.
# SCRIPT_TOOLS is relative to the project root: make cannot handle spaces in paths.

PLATFORMS := flutter react_native android ios
ifeq ($(filter $(PLATFORMS),$(PLATFORM)),)
$(error set PLATFORM in the Makefile to one of: $(PLATFORMS))
endif

.DEFAULT_GOAL := help

# Every script finds the project from here, whatever directory make was started in.
export PROJECT_ROOT := $(CURDIR)
# Expanded when a command runs, so it holds every file by then: help lists the project's own targets from them.
export PROJECT_MAKEFILES = $(filter-out $(SCRIPT_TOOLS)/%,$(MAKEFILE_LIST))
# Through the environment, never the command line: a note with quotes or a backtick would be read as shell code.
export ON DEVICE TEST ONLY NOTE STRIP DRY_RUN

# Where a release goes, typed as a second word. Alone it is no command, so it gets the frame's usual answer.
SEND_WORDS := testflight firebase
export SEND_TO = $(filter $(SEND_WORDS),$(MAKECMDGOALS))

FRAME = @bash $(SCRIPT_TOOLS)/common/run_command.sh $(strip $(PLATFORM)) $@

# Phony because a project has folders of these names, and make would call them up to date.
.PHONY: help setup setup-deep setup-env setup-fastlane setup-android-keystore show-android-sha check-env devices test analyze pull push icon

help: ## Start | Show this guide |
	$(FRAME)
setup: ## Start | Install everything a fresh clone needs |
	$(FRAME)
setup-deep: ## Start | Clear this project's caches, then setup |
	$(FRAME)

setup-env: ## Env | Create env_assets/ with blank templates |
	$(FRAME)
check-env: ## Env | Name what is missing or blank, never a value |
	$(FRAME)
env-%: ## Env | Install one flavor's files |
	$(FRAME)

devices: ## Daily | List every simulator, emulator and real device with its id | ON=ios|android
	$(FRAME)
run-%: ## Daily | Run the app in debug | DEVICE=<id> ON=ios|android
	$(FRAME)
test: ## Daily | Run the tests | TEST=<path or class>
	$(FRAME)
analyze: ## Daily | Lint the code |
	$(FRAME)

setup-fastlane: ## Release | Create the fastlane files release-ios needs, and install its gems |
	$(FRAME)
setup-android-keystore: ## Release | Make new Android debug and release keys in env_assets/keystore/ |
	$(FRAME)
show-android-sha: ## Release | Print the SHA-1 and SHA-256 of the Android keys, for the Firebase console |
	$(FRAME)
# The specific patterns only: make 3.81, the one macOS ships, takes the first pattern that matches.
release-ios-%: ## Release | Build the IPA, and send it to TestFlight when asked | testflight NOTE="<what to test>" ONLY=upload
	$(FRAME)
release-android-%: ## Release | Build the signed APK and AAB, and send the APK to Firebase when asked | firebase NOTE="<what to test>" ONLY=apk|aab
	$(FRAME)
release-both-%: ## Release | iOS and Android at the same time, with one build number | testflight firebase NOTE="<what to test>"
	$(FRAME)
deploy-be-%: ## Release | Deploy the backend | ONLY=rules|functions
	$(FRAME)

pull: ## Git | Bring the submodules and the project to their latest |
	$(FRAME)
push: ## Git | Push the submodules, then the project | DRY_RUN=1
	$(FRAME)

icon: ## Assets | Make every launcher icon from one artwork | STRIP=1
	$(FRAME)

# Everything else that is typed: an old name says its new one, a missing flavor is named. The names a project may
# have a folder of are spelled out: .DEFAULT skips a target that exists.
.PHONY: run env deploy-be release-ios release-android build
run env deploy-be release-ios release-android build:
	$(FRAME)
.DEFAULT:
	$(FRAME)

.PHONY: $(SEND_WORDS)
$(SEND_WORDS):
	$(if $(filter-out $(SEND_WORDS),$(MAKECMDGOALS)),@:,$(FRAME))
