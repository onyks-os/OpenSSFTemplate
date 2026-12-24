# ---------------------------------------------------------------------------
# python.mk — Python implementation of the lang-* target contract.
#
# Tools are resolved from .venv when present, otherwise from PATH, so the same
# commands work inside and outside an activated virtualenv.
# ---------------------------------------------------------------------------

VENV    ?= .venv
# What `make release-artifacts` must leave in dist/ (see make/release.mk).
RELEASE_EXPECT := *.whl *.tar.gz
PYTHON  ?= $(shell if [ -x $(VENV)/bin/python ]; then echo $(VENV)/bin/python; else command -v python3 || echo python3; fi)
RUFF    ?= $(shell if [ -x $(VENV)/bin/ruff ]; then echo $(VENV)/bin/ruff; else command -v ruff || echo ruff; fi)
MYPY    ?= $(shell if [ -x $(VENV)/bin/mypy ]; then echo $(VENV)/bin/mypy; else command -v mypy || echo mypy; fi)

.PHONY: lang-setup lang-lint lang-format lang-test lang-test-integration lang-fuzz lang-audit lang-build lang-clean install-locked coverage publish-test publish

lang-setup:
	@echo "==> [$(PROJECT_SHORT)] Creating virtualenv in $(VENV)..."
	@test -d $(VENV) || python3 -m venv $(VENV)
	@$(MAKE) --no-print-directory install-locked PYTHON=$(VENV)/bin/python

lang-lint:
	@echo "==> [$(PROJECT_SHORT)] Ruff check..."
	@$(RUFF) check $(SRC_DIRS) $(TEST_DIRS)
	@echo "==> [$(PROJECT_SHORT)] Ruff format check..."
	@$(RUFF) format --check $(SRC_DIRS) $(TEST_DIRS)
	@echo "==> [$(PROJECT_SHORT)] mypy..."
	@$(MYPY) $(SRC_DIRS)

lang-format:
	@echo "==> [$(PROJECT_SHORT)] Auto-formatting..."
	@$(RUFF) format $(SRC_DIRS) $(TEST_DIRS)
	@$(RUFF) check --fix $(SRC_DIRS) $(TEST_DIRS)

lang-test:
	@echo "==> [$(PROJECT_SHORT)] Unit tests..."
	@$(PYTHON) -m pytest $(TEST_DIRS) -v

lang-test-integration:
	@echo "==> [$(PROJECT_SHORT)] Integration tests..."
	@$(PYTHON) -m pytest $(TEST_DIRS) -v -m integration

lang-fuzz:
	@echo "==> [$(PROJECT_SHORT)] Hypothesis fuzz tests..."
	@$(PYTHON) -m pytest fuzzing/ -v

lang-audit:
	@echo "==> [$(PROJECT_SHORT)] pip-audit..."
	@$(PYTHON) -m pip_audit --require-hashes --disable-pip -r requirements/dev.txt

lang-build:
	@echo "==> [$(PROJECT_SHORT)] Building sdist and wheel..."
	@$(PYTHON) -m build --no-isolation --outdir $(DIST_DIR)

lang-clean:
	@rm -rf .pytest_cache .ruff_cache .mypy_cache .hypothesis *.egg-info htmlcov .coverage
	@find . -type d -name '__pycache__' -prune -exec rm -rf {} + 2>/dev/null || true

##@ Python extras

# --require-hashes refuses a download that is not the reviewed one. The project is
# installed without its dependencies, so `pip check` fails when pyproject.toml
# declares one that the lock does not have: run `make locks`.
install-locked: ## Install the locked development environment into $(PYTHON)
	@$(PYTHON) -m pip install --quiet --disable-pip-version-check --require-hashes -r requirements/dev.txt
	@$(PYTHON) -m pip install --quiet --disable-pip-version-check --no-deps --no-build-isolation -e .
	@$(PYTHON) -m pip check || { echo "!!! The lock does not match pyproject.toml. Run: make locks"; exit 1; }

# A floor, not a target: a drop below it fails `make coverage` here and in CI,
# so the two can never disagree about what "covered enough" means. Raise it as
# the suite grows; keep it under the measured value so one hard-to-reach branch
# does not block a fix.
COV_FAIL_UNDER ?= 90

coverage: ## Run the test suite with a coverage report and enforce the floor
	@$(PYTHON) -m pytest $(TEST_DIRS) --cov=$(PROJECT_PKG) --cov-report=term-missing \
		--cov-report=html --cov-report=xml --cov-fail-under=$(COV_FAIL_UNDER)

publish-test: build ## Upload the built distribution to TestPyPI
	@$(PYTHON) -m twine upload --repository testpypi $(DIST_DIR)/*

publish: build ## Upload the built distribution to PyPI
	@$(PYTHON) -m twine upload $(DIST_DIR)/*
