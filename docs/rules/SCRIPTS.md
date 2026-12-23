# Rules for the commands and scripts

## The frame

```mermaid
flowchart LR
  M["Makefile<br/>PLATFORM := flutter"] -->|make release-ios-dev| F["common/commands.mk<br/>every command"]
  F --> R["common/run_command.sh<br/>flavor dev is known, ONLY is allowed"]
  R -->|release-ios-%| C["flutter/commands.conf<br/>release_ios.sh"]
  C --> S["flutter/release_ios.sh dev"]
```

| Rule | Why |
|---|---|
| Only `common/commands.mk` defines a command | One name for one thing in every project |
| A command enters the frame, then every `commands.conf` | A platform that lacks it says `none: <reason>` |
| The list stays minimal | A command earns its place when every project types it |
| Verb first, flavor last, then where it goes: `release-ios-prod testflight` | Both are typed, never defaulted: without the last word nothing is sent |
| An old name goes to `common/old_names.conf` | It prints the new one and never runs something else |
| One project's command stays in its `Makefile` | |

## What a command does

| Rule | Why |
|---|---|
| Every release and deploy installs its flavor's config first | A build must not take the config the checkout last held |
| The backend is never a step of a release | `deploy-be-<flavor>` is its own command |
| All that is missing is named at once, before anything changes | `common/lib/need.sh`: one line per thing, with its fix |
| Every TestFlight note opens with `<flavor> - <version> (<build>)` | `NOTE` goes under it |
| A deep clean clears this project only | Caches of the machine serve other projects |
| No value from `env_assets/` is ever printed | Logs are copied |

## Writing a script

| Rule | Why |
|---|---|
| Source the platform's `lib/common.sh`; it finds the project from `PROJECT_ROOT` | Runs from any folder |
| Read options under their frame names: `ON`, `DEVICE`, `TEST`, `ONLY`, `NOTE`, `SEND_TO` | One spelling everywhere |
| Keep a script's path once CI calls it | `tests/frame_test.sh` lists those paths |
| Works on bash 3.2 and make 3.81 | What macOS ships |
| What two platforms need goes to `common/lib/` | |
| Run `make test` here before a commit | It runs every platform on throwaway projects |
