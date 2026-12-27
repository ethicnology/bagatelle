SHELL := /bin/bash

export FLUTTER_ROOT := /home/debian/fvm/versions/3.50.4
export JAVA_HOME := /home/debian/.local/lib/jvm/jdk-21.0.13.1+2
export ANDROID_HOME := /home/debian/Android/Sdk
export ANDROID_SDK_ROOT := $(ANDROID_HOME)
export PATH := $(FLUTTER_ROOT)/bin:$(JAVA_HOME)/bin:$(ANDROID_HOME)/platform-tools:$(PATH)

# bash -l may restore the host's login PATH. Set the pinned PATH again inside it.
HEAVY ?= $(HOME)/bin/heavy
heavy = $(if $(strip $(HEAVY)),$(HEAVY) bash -lc 'export PATH="$$FLUTTER_ROOT/bin:$$JAVA_HOME/bin:$$ANDROID_HOME/platform-tools:$$PATH"; $(1)',$(1))
.DEFAULT_GOAL := audit
.PHONY: bootstrap deps l10n analyze fix-check unit-test build-runner web apk apk-prod apk-release appbundle audit

bootstrap: l10n
	$(call heavy,dart run melos bootstrap)

deps:
	$(call heavy,flutter pub get)

l10n: deps
	$(call heavy,cd features/group && flutter gen-l10n)

analyze:
	$(call heavy,flutter analyze --no-pub --fatal-infos --fatal-warnings)

fix-check:
	$(call heavy,output=$$(dart fix --dry-run 2>&1) || { printf "%s\n" "$$output"; exit 1; }; printf "%s\n" "$$output"; grep -Fxq "Nothing to fix!" <<< "$$output")

unit-test:
	$(call heavy,dart run melos run unit-test && dart run melos run flutter-test)

build-runner:
	$(call heavy,dart run melos run build-runner)

web:
	$(call heavy,flutter build web --no-pub --release --no-web-resources-cdn && dart compile js -O2 --no-source-maps tool/web_crypto_worker.dart -o build/web/crypto_worker.js && rm -f build/web/crypto_worker.js.deps)

apk: export ORG_GRADLE_PROJECT_allowDebugSignedRelease ?= true
apk:
	$(call heavy,flutter build apk --no-pub --release --split-per-abi --target-platform android-arm64)

apk-prod: apk-release

apk-release:
	$(call heavy,unset ORG_GRADLE_PROJECT_allowDebugSignedRelease; flutter build apk --no-pub --release --split-per-abi --target-platform android-arm64)

appbundle:
	$(call heavy,flutter build appbundle --no-pub --release --target-platform android-arm64)

# Run the static checks before any commands that could refresh dependency state.
audit:
	dart tool/audit.dart
	$(MAKE) analyze fix-check unit-test
