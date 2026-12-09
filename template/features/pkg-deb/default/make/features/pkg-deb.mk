# ---------------------------------------------------------------------------
# pkg-deb.mk — the .deb, built by packaging/deb/build.sh (module: pkg-deb).
# Published by .github/workflows/package-deb.yml.
# ---------------------------------------------------------------------------

.PHONY: package-deb

##@ Distribution packages

package-deb: lang-build ## Build the .deb into dist/ (packaging/deb/build.sh)
	@echo "==> [$(PROJECT_SHORT)] Building the .deb..."
	@./packaging/deb/build.sh "$(DIST_DIR)" "$(VERSION)"
