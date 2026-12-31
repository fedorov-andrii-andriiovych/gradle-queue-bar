.PHONY: app install uninstall test e2e screenshots
APP = build/Gradle Queue Bar.app
DEST ?= $(HOME)/Applications

app: ## build/Gradle Queue Bar.app
	swift build -c release --product GradleQueueBar
	rm -rf "$(APP)"
	mkdir -p "$(APP)/Contents/MacOS"
	cp Info.plist "$(APP)/Contents/"
	cp "$$(swift build -c release --show-bin-path)/GradleQueueBar" "$(APP)/Contents/MacOS/"
	codesign --force --sign - "$(APP)"

install: app ## into ~/Applications, and start it
	-pkill -x GradleQueueBar
	mkdir -p "$(DEST)"
	rm -rf "$(DEST)/Gradle Queue Bar.app"
	cp -R "$(APP)" "$(DEST)/"
	open "$(DEST)/Gradle Queue Bar.app"

uninstall:
	-pkill -x GradleQueueBar
	rm -rf "$(DEST)/Gradle Queue Bar.app"
	-defaults delete io.github.xelon-ua.gradle-queue-bar

test:
	swift test

e2e: ## against a real gradleq, in a queue of its own: make e2e GRADLEQ=../gradle-queue/bin/gradleq
	GRADLEQ="$(abspath $(GRADLEQ))" swift run e2e

screenshots: ## every state of the app as a picture, in build/screenshots
	mkdir -p build/screenshots
	SCREENSHOTS="$(CURDIR)/build/screenshots" swift test --filter RenderTests
