# ---------------------------------------------------------------------------
# pkg-rpm.mk — the .rpm, built by packaging/rpm/build.sh from
# packaging/rpm/{{PROJECT_DIST}}.spec (module: pkg-rpm).
# Published by .github/workflows/package-rpm.yml.
# ---------------------------------------------------------------------------

.PHONY: package-rpm

##@ Distribution packages

package-rpm: lang-build ## Build the .rpm into dist/ (packaging/rpm/build.sh)
	@echo "==> [$(PROJECT_SHORT)] Building the .rpm..."
	@./packaging/rpm/build.sh "$(DIST_DIR)" "$(VERSION)"
