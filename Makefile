APP_NAME="authcrunch"
APP_VERSION:=$(shell cat VERSION | head -1)
GIT_COMMIT:=$(shell git describe --dirty --always)
GIT_BRANCH:=$(shell git rev-parse --abbrev-ref HEAD -- | head -1)
LATEST_GIT_COMMIT:=$(shell git log --format="%H" -n 1 | head -1)
BUILD_USER:=$(shell whoami)
BUILD_DATE:=$(shell date +"%Y-%m-%d")
BUILD_DIR:=$(shell pwd)

# Fetch published module contents even when the local Go config uses direct.
# Checksum verification remains enabled; override for a custom module proxy.
SYNC_GOPROXY ?= https://proxy.golang.org,direct

all: build_info build
	@echo "$@: complete"

.PHONY: build_info
build_info:
	@echo "Version: $(APP_VERSION), Branch: $(GIT_BRANCH), Revision: $(GIT_COMMIT)"
	@echo "Build on $(BUILD_DATE) by $(BUILD_USER)"

.PHONY: build
build:
	@echo "$@: started"
	@rm -rf ./bin/$(APP_NAME)
	@go build -v -o ./bin/$(APP_NAME) main.go
	@./bin/$(APP_NAME) version
	@./bin/$(APP_NAME) fmt ./Caddyfile --overwrite
	@#bin/$(APP_NAME) validate --config ./Caddyfile
	@echo "$@: complete"

.PHONY: dep
dep:
	@echo "$@: started"
	@versioned || go install github.com/greenpau/versioned/cmd/versioned@latest
	@echo "$@: complete"

.PHONY: sync-versions
sync-versions:
	@PYTHONDONTWRITEBYTECODE=1 python3 assets/scripts/plugin_versions.py sync
	@$(MAKE) sync-release-version

.PHONY: sync-release-version
sync-release-version:
	@bash assets/scripts/release_version.sh sync

.PHONY: check-release-version
check-release-version:
	@bash assets/scripts/release_version.sh check "$(RELEASE_TAG)"
	@PYTHONDONTWRITEBYTECODE=1 python3 assets/scripts/plugin_versions.py check

.PHONY: test-automation
test-automation:
	@PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s assets/scripts/tests -p 'test_*.py'

# Builds an isolated instance and provisions a pinned browser on first use.
# Configuration is passed through E2E_LOGIN_* environment/Make variables.
export E2E_LOGIN_OUTPUT E2E_LOGIN_PROFILES E2E_LOGIN_BINARY E2E_LOGIN_INSTALL_DEPS E2E_LOGIN_ASK_PORT
.PHONY: e2e-login-test
e2e-login-test:
	@PYTHONDONTWRITEBYTECODE=1 python3 assets/scripts/e2e_login.py

.PHONY: sync-mod
sync-mod:
	@echo "$@: started"
	@GOPROXY="$(SYNC_GOPROXY)" go mod tidy
	@go mod verify
	@echo "$@: complete"

.PHONY: sync-commit
sync-commit:
	@echo "$@: started"
	@git add Dockerfile Makefile VERSION go.mod go.sum
	@echo "git commit -m 'ops: upgraded to caddy-security v$$(cat VERSION)'"
	@echo "$@: complete"

.PHONY: sync
sync:
	@$(MAKE) sync-versions
	@$(MAKE) sync-mod
	@$(MAKE) check-release-version
	@$(MAKE) build
	@$(MAKE) sync-commit
	@echo "$@: complete"

.PHONY: release
release:
	@echo "$@: started"
	@if [ $(GIT_BRANCH) != "main" ]; then echo "cannot release to non-main branch $(GIT_BRANCH)" && false; fi
	@git diff-index --quiet HEAD -- || ( echo "git directory is dirty, commit changes first" && false )
	@$(MAKE) check-release-version
	@$(MAKE) sync-mod
	@git diff-index --quiet HEAD -- || ( echo "module files changed, commit changes first" && false )
	@release_version="$$(bash assets/scripts/release_version.sh)" || exit $$?; \
		if git show-ref --verify --quiet "refs/tags/v$$release_version"; then \
			echo "release v$$release_version already exists locally"; exit 1; \
		fi; \
		remote_tag="$$(git ls-remote --tags origin "refs/tags/v$$release_version")" || exit $$?; \
		if [ -n "$$remote_tag" ]; then \
			echo "release v$$release_version already exists on origin"; exit 1; \
		fi
	@git tag -a v`cat VERSION | head -1` -m "v`cat VERSION | head -1`"
	@git push
	@git push origin "refs/tags/v$$(cat VERSION)"
	@echo "$@: complete"
