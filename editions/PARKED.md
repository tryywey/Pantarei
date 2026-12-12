# Parked Edition Generator and Release Tooling

This directory is not part of the active Pantarei sync, installer or launcher workflow.

It is retained for historical reference and for a future, separately reviewed decision. The active
Player Packwiz distribution uses the repository-root `pack.toml` and `index.toml`.

- The generator, frozen inventory, policy, evidence, release tooling and validation script remain here.
- Edition-specific tests are under `editions/tests/` and are not part of the core test suite.
- Historical TASK-015B and TASK-015C reports are archived here.
- `editions/**` is excluded from Packwiz distribution by `.packwizignore`.
- No automatic commit or push exists in this tooling or in the active sync workflow.
- The parked release tooling still assumes the former `editions/player/index.toml` alias design. The active
  `Assert-Distribution` only accepts a root `index.toml`, so do not run the parked release `apply` against
  the live repository without a separate design review.
- The Windows installer `-Edition player/server` setting is separate from this generator and remains active.

If this tooling is ever reactivated, review its approval and publication assumptions against the current
`sync.ps1` flow first. Do not use it to publish without explicit human review.
