# Script conventions

The scripts in `scripts/` follow these conventions, so each part stays small and easy to follow.

- **One job per function:** each function's body has five lines of code or fewer.
- **Arguments named first:** a function's first line names its arguments, such as `local step_name=$1`.
- **No global changes:** no function changes a global variable. Values set at the top level are read-only, and everything else is passed as an argument or kept in a function's local variables.
- **Lint and layout:** every shell script in the repo passes [ShellCheck](https://www.shellcheck.net), with the settings in `.shellcheckrc`, and keeps [shfmt](https://github.com/mvdan/sh)'s layout, set in `.editorconfig`: 2-space indents, and `|` and `&&` starting a continued line. `./scripts/shell-checks.sh` checks both, and `./scripts/shell-checks.sh --fix` applies the layout. A ShellCheck check is turned off only for one line, with a `# shellcheck disable=` line above it and a Reason comment above that.
