export FLUTTER_ROOT := /home/debian/fvm/versions/3.50.3
export JAVA_HOME := /home/debian/.local/lib/jvm/jdk-21.0.13.1+2
export ANDROID_HOME := /home/debian/Android/Sdk
export ANDROID_SDK_ROOT := $(ANDROID_HOME)
export PATH := $(FLUTTER_ROOT)/bin:$(JAVA_HOME)/bin:$(ANDROID_HOME)/platform-tools:$(PATH)

# bash -l may restore the host's login PATH. Set the pinned PATH again inside it.
heavy = $(HOME)/bin/heavy bash -lc 'export PATH="$$FLUTTER_ROOT/bin:$$JAVA_HOME/bin:$$ANDROID_HOME/platform-tools:$$PATH"; $(1)'
.DEFAULT_GOAL := audit
.PHONY: bootstrap deps analyze fix-check unit-test build-runner web apk audit

bootstrap: deps
	$(call heavy,dart run melos bootstrap)

deps:
	$(call heavy,flutter pub get)

analyze:
	$(call heavy,flutter analyze --no-pub --fatal-infos --fatal-warnings)

fix-check:
	$(call heavy,output=$$(dart fix --dry-run 2>&1) || { printf "%s\n" "$$output"; exit 1; }; printf "%s\n" "$$output"; grep -Fxq "Nothing to fix!" <<< "$$output")

unit-test:
	$(call heavy,dart run melos run unit-test && dart run melos run flutter-test)

build-runner:
	$(call heavy,dart run melos run build-runner)

web:
	$(call heavy,flutter build web --no-pub)

apk:
	$(call heavy,flutter build apk --no-pub)

# Run the static checks before any commands that could refresh dependency state.
audit:
	dart tool/audit.dart
	$(MAKE) analyze fix-check unit-test
