SHELL := /bin/bash

export FLUTTER_ROOT ?= $(HOME)/fvm/versions/3.50.4
export JAVA_HOME ?= $(HOME)/.local/lib/jvm/jdk-21.0.13.1+2
export ANDROID_HOME ?= $(HOME)/Android/Sdk
export ANDROID_SDK_ROOT ?= $(ANDROID_HOME)
export PATH := $(FLUTTER_ROOT)/bin:$(JAVA_HOME)/bin:$(ANDROID_HOME)/platform-tools:$(PATH)

# bash -l may restore the host's login PATH. Set the pinned PATH again inside it.
HEAVY ?= $(wildcard $(HOME)/bin/heavy)
DART ?= dart
WEB_OUTPUT ?= build/web
INVITE_JAVA_PACKAGE := org/ethicnology/bagatelle
INVITE_TEST_OUTPUT := build/invitation-link-test
heavy = $(if $(strip $(HEAVY)),$(HEAVY) bash -lc 'export PATH="$$FLUTTER_ROOT/bin:$$JAVA_HOME/bin:$$ANDROID_HOME/platform-tools:$$PATH"; $(1)',$(1))
web_origin_define = $(if $(strip $(BAGATELLE_WEB_ORIGIN)), "--dart-define=BAGATELLE_WEB_ORIGIN=$(BAGATELLE_WEB_ORIGIN)")
.DEFAULT_GOAL := audit
.PHONY: bootstrap deps l10n analyze fix-check unit-test invitation-link-test build-runner update-rates web apk apk-prod apk-release apk-unsigned appbundle audit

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

unit-test: invitation-link-test
	$(call heavy,dart run melos run unit-test && dart run melos run flutter-test)

invitation-link-test:
	mkdir -p "$(INVITE_TEST_OUTPUT)"
	javac -d "$(INVITE_TEST_OUTPUT)" \
		android/app/src/main/java/$(INVITE_JAVA_PACKAGE)/InvitationLink.java \
		android/app/src/test/java/$(INVITE_JAVA_PACKAGE)/InvitationLinkTest.java
	java -cp "$(INVITE_TEST_OUTPUT)" org.ethicnology.bagatelle.InvitationLinkTest

build-runner:
	$(call heavy,dart run melos run build-runner)

update-rates:
	$(call heavy,$(DART) run tool/update_static_rates.dart)

# For a fresh pricing snapshot at deployment time, run update-rates first.
web:
	$(call heavy,flutter build web --no-pub --release --no-web-resources-cdn --output="$(WEB_OUTPUT)" && dart compile js -O2 --no-source-maps tool/web_crypto_worker.dart -o "$(WEB_OUTPUT)/crypto_worker.js" && rm -f "$(WEB_OUTPUT)/crypto_worker.js.deps")

apk: export ORG_GRADLE_PROJECT_allowDebugSignedRelease ?= true
apk:
	$(call heavy,flutter build apk --no-pub --release --split-per-abi --target-platform android-arm64$(web_origin_define))

apk-prod: apk-release

apk-release:
	$(call heavy,BAGATELLE_REQUIRE_PRODUCTION_SIGNING=true flutter build apk --no-pub --release --split-per-abi --target-platform android-arm64$(web_origin_define))

apk-unsigned:
	$(call heavy,flutter pub get --enforce-lockfile && BAGATELLE_UNSIGNED_RELEASE=true flutter build apk --no-pub --release --split-per-abi --target-platform android-arm64$(web_origin_define))
	# Flutter copies even an unsigned split to its canonical release filename.
	mv build/app/outputs/flutter-apk/app-arm64-v8a-release.apk build/app/outputs/flutter-apk/app-arm64-v8a-release-unsigned.apk

appbundle:
	$(call heavy,BAGATELLE_REQUIRE_PRODUCTION_SIGNING=true flutter build appbundle --no-pub --release --target-platform android-arm64$(web_origin_define))

# Run the static checks before any commands that could refresh dependency state.
audit:
	dart tool/audit.dart
	$(MAKE) analyze fix-check unit-test
