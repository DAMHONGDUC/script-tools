# For this repo only: a project includes common/commands.mk instead (README.md).
.DEFAULT_GOAL := help
.PHONY: help test

help: ## The guide of every platform
	@for platform in flutter react_native android ios; do \
	  PROJECT_ROOT="$(CURDIR)" bash common/help.sh $$platform; echo; \
	done

test: ## Every test in tests/
	@bash tests/run_all.sh
