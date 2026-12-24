# ---------------------------------------------------------------------------
# mutation.mk — do the tests notice when the code is wrong? (module: mutation)
# ---------------------------------------------------------------------------

.PHONY: mutation mutation-setup

# The lowest acceptable share of killed mutants, in percent. A ratchet: when the
# score rises, raise the floor to match in the same pull request.
MUTATION_FLOOR ?= 50

##@ Mutation testing

mutation-setup: ## Install mutmut from its lock, next to the development tools
	@$(PYTHON) -m pip install --require-hashes -r .github/requirements/mutation.txt

mutation: ## Mutate the code; fail if too few mutants are caught
	@$(PYTHON) -m mutmut run
	@$(PYTHON) -m mutmut results --all true > mutants/results.txt
	@$(PYTHON) scripts/mutation_score.py mutants/results.txt --floor $(MUTATION_FLOOR)
