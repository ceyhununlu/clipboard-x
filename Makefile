APP_NAME := ClipboardX
BUNDLE_ID := com.ceyhununlu.clipboardx
APP := build/$(APP_NAME).app
INSTALL_DIR := /Applications
# The side-by-side development copy (see `make dev`).
DEV_NAME := ClipboardX Dev
DEV_BUNDLE_ID := $(BUNDLE_ID).dev
DEV_APP := build/$(DEV_NAME).app

.DEFAULT_GOAL := help

.PHONY: help
help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

.PHONY: build
build: ## Compile in debug
	swift build

.PHONY: test
test: ## Run the whole test suite (verbose: one line per test)
	swift test

.PHONY: check
check: ## Quiet build + tests: one line on success, only failures otherwise. FILTER=name narrows it
	@Scripts/check.sh '$(FILTER)'

.PHONY: app
app: ## Assemble build/ClipboardX.app (universal, ad-hoc signed by default)
	@Scripts/build-app.sh

.PHONY: dist
dist: app ## Build ad-hoc zip + DMG under build/
	@Scripts/package-release.sh

.PHONY: dmg
dmg: app ## Build an ad-hoc drag-to-Applications DMG under build/
	@Scripts/package-dmg.sh

.PHONY: verify
verify: test app ## Run the tests, then build the bundle

.PHONY: install
install: app ## Replace /Applications/ClipboardX.app with this build and relaunch it
	@if pgrep -x $(APP_NAME) >/dev/null; then \
		echo "==> Quitting the running $(APP_NAME)"; \
		osascript -e 'quit app "$(APP_NAME)"' 2>/dev/null || pkill -x $(APP_NAME) || true; \
		sleep 1; \
	fi
	rm -rf "$(INSTALL_DIR)/$(APP_NAME).app"
	cp -R "$(APP)" "$(INSTALL_DIR)/"
	@echo "==> Installed $(INSTALL_DIR)/$(APP_NAME).app"
	@echo "    Tip: IDENTITY=auto make install keeps Accessibility across rebuilds"
	open "$(INSTALL_DIR)/$(APP_NAME).app"

.PHONY: run
run: app ## Quit any running ClipboardX and launch the release build (uses your real history; prefer `make dev`)
	@pkill -x $(APP_NAME) 2>/dev/null || true
	open "$(APP)"

.PHONY: stop
stop: ## Quit the running ClipboardX, including an installed copy
	@pkill -x $(APP_NAME) 2>/dev/null && echo "==> Stopped" || echo "==> Not running"

.PHONY: logs
logs: ## Stream the app's log output
	log stream --predicate 'subsystem == "$(BUNDLE_ID)"' --level debug --style compact

# OPEN_FLAGS=-g launches without taking focus; ARGS are passed to the app,
# e.g. `make dev ARGS="-showHistoryOnLaunch YES"` opens the popup at launch.
.PHONY: dev
dev: ## Build + launch "ClipboardX Dev" (⌃⇧⌘V): own bundle id, prefs and history; safe next to an installed copy
	@DEV=1 Scripts/build-app.sh
	@pkill -x "$(DEV_NAME)" 2>/dev/null || true
	open $(OPEN_FLAGS) "$(DEV_APP)" $(if $(ARGS),--args $(ARGS))

.PHONY: smoke
smoke: ## Launch the dev copy and check the popup and Settings really appear (shows them briefly)
	@Scripts/smoke.sh

.PHONY: paste-test
paste-test: ## Paste repeatedly into TextEdit/Terminal and count what lands (needs Accessibility for the dev copy). TARGET= MODE= ROUTE= N=
	@Scripts/paste-test.sh $(or $(TARGET),textedit) $(or $(MODE),popup) $(or $(ROUTE),targetProcess) $(or $(N),20)

.PHONY: update-rehearsal
update-rehearsal: ## Prove an installed copy really updates itself via a local feed. FROM=v1.1.0 uses a released version as the old copy
	@Scripts/update-rehearsal.sh $(or $(FROM),current)

.PHONY: dev-stop
dev-stop: ## Quit the dev copy (never the installed app)
	@pkill -x "$(DEV_NAME)" 2>/dev/null && echo "==> Stopped $(DEV_NAME)" || echo "==> $(DEV_NAME) not running"

.PHONY: dev-logs
dev-logs: ## Stream the dev copy's log output
	log stream --predicate 'subsystem == "$(DEV_BUNDLE_ID)"' --level debug --style compact

.PHONY: dev-reset
dev-reset: dev-stop ## Delete the dev copy's history and preferences (never the installed app's)
	rm -rf "$(HOME)/Library/Application Support/$(DEV_NAME)"
	defaults delete $(DEV_BUNDLE_ID) 2>/dev/null || true
	@echo "==> Cleared $(DEV_NAME) data"

.PHONY: reset-permissions
reset-permissions: ## Forget the Accessibility grant (macOS re-asks next launch)
	tccutil reset Accessibility $(BUNDLE_ID) || true

.PHONY: reset-data
reset-data: ## Delete your real stored history and preferences (not the dev copy's)
	rm -rf "$(HOME)/Library/Application Support/$(APP_NAME)"
	defaults delete $(BUNDLE_ID) 2>/dev/null || true
	@echo "==> Cleared history and preferences"

.PHONY: clean
clean: ## Remove build products
	swift package clean
	rm -rf .build build
