.PHONY: bindings build app open test run fmt lint docs infra

bindings:
	./scripts/generate-macos-bindings.sh

build: bindings
	cargo build --workspace
	swift build --package-path shells/macos

app: build
	./scripts/package-macos-app.sh

open:
	./scripts/launch-macos-app.sh --check
	$(MAKE) app
	./scripts/launch-macos-app.sh

test: build
	cargo test --workspace
	swift test --package-path shells/macos
	LUPKA_APP_DIR="$(CURDIR)/target/macos/test/Lupka.app" ./scripts/package-macos-app.sh
	LUPKA_APP_DIR="$(CURDIR)/target/macos/test/Lupka.app" ./scripts/test-macos-app.sh

run: bindings
	swift run --package-path shells/macos lupka

fmt:
	cargo fmt --all

lint:
	cargo fmt --all --check
	cargo clippy --workspace --all-targets -- -D warnings

docs:
	python3 scripts/check-docs.py
	ruby scripts/check-issue-forms.rb

infra:
	tofu -chdir=infra/github fmt -check
	tofu -chdir=infra/github init -backend=false -input=false -lockfile=readonly
	tofu -chdir=infra/github validate
