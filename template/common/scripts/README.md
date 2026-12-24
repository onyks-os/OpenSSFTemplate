# scripts/

Operational shell scripts. Everything here is linted by `make lint-shell` (ShellCheck) and must:

- start with `#!/usr/bin/env bash` and `set -euo pipefail`;
- resolve its own directory rather than assuming the caller's working directory;
- be idempotent, or refuse to run twice with a clear message;
- print what it is about to change to the system *before* changing it.

| Script | Purpose |
| :----- | :------ |
| `verify.sh` | Full local gate; invoked by `make verify` in CI and by hand. |
| `update-locks.sh` | Regenerate the Python lock files; invoked by `make locks`. |
| `apply-rulesets.sh` | Create or update the GitHub rulesets; invoked by `make rulesets`. |
<!-- TODO(template): add install.sh / uninstall.sh here if this project touches the host system. -->
