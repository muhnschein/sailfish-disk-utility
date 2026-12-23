# SPDX-License-Identifier: GPL-3.0-or-later

CARGO ?= cargo
PYTHON ?= python3
SDK_IMAGE ?= mirror.gcr.io/coderus/sailfishos-platform-sdk-aarch64:5.2.0.15@sha256:e5f7596d14502746b308c3dde36f65fc25d7f76c45a01acaed56a1f55b76f592
TARGET ?= SailfishOS-5.2.0.15-aarch64
export SDK_IMAGE TARGET
MUTANTS_DIFF ?= mutants.diff
MUTANTS_PATHS = crates/diskutil-core/src
TOOL_TESTS = -m unittest discover -s tools -p '*_test.py'

.PHONY: check comments-check waits-check changelog-check tools-test ci-test fmt-check clippy test coverage clippy-report mutants-diff mutants-paths rpm check-rpm clean

check: comments-check waits-check changelog-check tools-test ci-test

comments-check:
	$(PYTHON) tools/no_comments.py

waits-check:
	$(PYTHON) tools/test_waits.py

changelog-check:
	$(PYTHON) tools/changelog.py --check

tools-test:
	$(PYTHON) $(TOOL_TESTS)

ci-test:
	./tools/ci/changes-test.sh
	./tools/ci/pr-rules-test.sh
	./tools/ci/apt-install-selftest.sh

coverage:
	mkdir -p coverage
	$(PYTHON) -m coverage run --data-file=coverage/python.data --source=tools --omit='*_test.py' $(TOOL_TESTS)
	$(PYTHON) -m coverage xml --data-file=coverage/python.data -o coverage/python.xml

ifneq ($(wildcard Cargo.toml),)
check: fmt-check clippy test

coverage: coverage-rust
endif

fmt-check:
	$(CARGO) fmt --all -- --check

clippy:
	$(CARGO) clippy --locked --workspace --all-targets -- -D warnings

test:
	QT_QPA_PLATFORM=offscreen $(CARGO) nextest run --locked --workspace
	$(CARGO) test --locked --workspace --doc

.PHONY: coverage-rust
coverage-rust:
	mkdir -p coverage
	QT_QPA_PLATFORM=offscreen $(CARGO) llvm-cov --locked --workspace --lcov --output-path coverage/lcov.info

clippy-report:
	mkdir -p coverage
	$(CARGO) clippy --locked --workspace --all-targets --message-format=json > coverage/clippy.json

mutants-diff:
	CARGO_PROFILE_DEV_DEBUG=none QT_QPA_PLATFORM=offscreen $(CARGO) mutants --workspace --no-shuffle -j 2 --timeout 300 --test-tool nextest --in-diff $(MUTANTS_DIFF) -- --no-tests=pass --max-fail=1:immediate || \
		{ status=$$?; [ $$status -eq 3 ] && [ ! -s mutants.out/missed.txt ]; }

mutants-paths:
	@echo $(MUTANTS_PATHS)

rpm:
	./tools/ci/build-rpm.sh

check-rpm:
	./tools/ci/check-rpm.sh

clean:
	rm -rf coverage mutants.out* RPMS prebuilt build-sdk-cross target
