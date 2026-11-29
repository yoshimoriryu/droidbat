APP := build/DroidBat.app
DEST := $(HOME)/Applications/DroidBat.app

.PHONY: test app run install uninstall resources clean

# Quit a running copy and wait until it is gone, so `open` starts a fresh one.
STOP := pkill -x DroidBat; while pgrep -x DroidBat >/dev/null; do sleep 0.2; done

test:
	swift test

app:
	./scripts/build-app.sh

run: app
	-$(STOP)
	open "$(APP)"

install: app
	-$(STOP)
	mkdir -p "$(HOME)/Applications"
	rm -rf "$(DEST)"
	ditto "$(APP)" "$(DEST)"
	open "$(DEST)"

uninstall:
	-$(STOP)
	rm -rf "$(DEST)"

resources: app
	./scripts/resource-check.sh

clean:
	rm -rf .build build
