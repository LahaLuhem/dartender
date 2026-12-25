Shared CI for my Dart and Flutter packages on pub.dev. Every package repo calls the workflows here,
so a fix lands once instead of six times. \
A bartender for Dart: one bar, serves every pub the same drinks the same pour.

> [!NOTE]
> Under construction.

## How it fits together

The jobs live here, and every package repo runs them from `main`. A package repo keeps a few small
files and some GitHub settings the jobs count on. [`setup.sh`](#setting-up-a-repo) makes all of them
but `.fvmrc` and [the analyzer's](#the-analyzer), which go in by hand.

| In a package repo | What it's for |
|---|---|
| The caller workflows in `.github/workflows/` | Run the workflows here, see [Calling it](#calling-it) |
| `analysis_options.yaml`, and `dartender_lints` in the dev dependencies | The analyzer's settings, shared, see [The analyzer](#the-analyzer) |
| `.fvmrc` | The Flutter version the jobs install. Not `stable`, which Renovate can't bump |
| `.github/lint-checks.json` | Which linters run, see [The linters](#the-linters) |
| `.github/compose.yaml` | How the linters run, and at which version, see [The linters](#the-linters) |
| `.github/codegen.json` | The generators to run, where the repo has any |
| `.github/dependabot.yml` | What Dependabot keeps up to date |
| The `dartender` ruleset, the `sem-*` labels and the merge settings on GitHub | Required checks, and a changelog section for each PR |

Anything only one repo needs, like browser tests, lives in a workflow of that repo's own, next to
the callers.

## Setting up a repo

`scripts/setup/setup.sh` gets a package repo ready for the workflows here. Run it when a repo moves
onto dartender, and [again](#when-to-run-it-again) when something changes.

### What you need

- **bash 5.** macOS still ships 3.2, so `brew install bash`.
- **Docker, running.** Every other tool the setup uses comes in an image that `setup.sh` builds.
- **gh, logged in as the repo's admin.** The setup changes the repo's settings with that login.

### Running it

From the root of a clone of the repo:

```bash
(
  tmp=$(mktemp -d) && trap 'rm -rf "$tmp"' EXIT INT TERM \
    && curl -fsSL https://github.com/LahaLuhem/dartender/archive/main.tar.gz \
       | tar -xz -C "$tmp" --strip-components=1 \
    && bash "$tmp/scripts/setup/setup.sh"
)
```

The first run takes longer, while Docker builds the image.

It asks before each part, and for the callers' settings. Enter takes the starting answer:

| It asks | Starting from |
|---|---|
| Write the callers, `lint-checks.json`, `compose.yaml` and `renovate.json`? | Yes |
| Upload coverage to Coveralls? | What the `ci` caller passes now, or else `ci.yml`'s default |
| The lowest line coverage that passes | The same |
| Globs to leave out of coverage, besides generated code | The same |
| The lowest coverage for `benchmark/python`'s tests, 0 for none, where there's one | The same |
| Lints for CI's Analyze to ignore, see [The analyzer](#the-analyzer) | The same |
| The shell scripts for ShellCheck | What ShellCheck checks now, or else `scripts/*.sh` when there's no `lint-checks.json` yet and that finds any |
| Write `dependabot.yml`? | Yes |
| Set the ruleset, labels and merge settings on GitHub? | Yes |

The ones in the middle only come up after a yes to the callers, and a no leaves a part as it is.
Put `-y` after `setup.sh` to take every starting answer, which it needs when there's no terminal.

Then look over what it wrote, and commit it. If the repo has an older ruleset, the first run says to
delete it, since nothing runs its required checks anymore.

### What it sets

| What | Where | Taken from |
|---|---|---|
| The `ci`, `conventions`, `auto-merge`, `publish`, `changelog` and `release` callers, plus `codegen` where the repo has a `.github/codegen.json` | `.github/workflows/`, for you to commit | The templates in [`bricks/callers/`](bricks/callers/), your answers, and the packages the repo publishes |
| `lint-checks.json` | `.github/`, for you to commit | The same |
| `renovate.json`, which keeps `.fvmrc` current | the repo root, for you to commit | The same |
| `compose.yaml`, which the linters run through | `.github/`, for you to commit | linterpol's newest release, or the version the repo is on |
| `dependabot.yml`, a weekly block for each folder Dependabot has to watch | `.github/`, for you to commit | The repo's files, new ones included |
| The `dartender` ruleset, which requires `ci / ok` and `conventions / ok` and lets the changelog App past | GitHub | [`protected.example.json`](scripts/setup/protected.example.json) |
| The `sem-*` labels, one per changelog section | GitHub | [`sem-labels.json`](scripts/sem-labels.json) |
| Merge settings, like rebase merges only and auto-merge | GitHub | [`apply.sh`](scripts/setup/apply.sh) |

Running it again is safe, since GitHub settings that are already right stay as they are. The files
get rewritten whole, so hand edits don't survive. The exception is `compose.yaml`, which keeps the
version Dependabot bumps and any services you add.

### The repo's own checks

A check only one repo runs, like browser tests, goes in a ruleset of the repo's own, made under
**Settings → Rules → Rulesets**. GitHub requires every ruleset's checks, so both have to pass.

- **Give it a name of its own.** The setup takes over the one called `dartender`.
- **Point it at the default branch, and add the check** by its job's `name:`, or the job's id when
  it has none.
- **Add the repo's admins and the changelog App to its bypass list.** Each ruleset has its own, and
  the App's changelog commits and releases have to get past them all.

### When to run it again

- **The repo gets something new for Dependabot to watch**, like an example app. CI's Dependabot
  config job fails and names it.
- **dartender changes what it writes or sets**, like a new label.
- **An answer changes**, like the lowest coverage.
- **A package starts or stops publishing**, since the release form lists the ones that do.

<details>
<summary>What happens under the hood</summary>

`setup.sh` builds the `dartender-setup` image from
[`scripts/setup/Dockerfile`](scripts/setup/Dockerfile) and runs
[`inside.sh`](scripts/setup/inside.sh) in it. The clone comes in as the working folder, dartender's
scripts come in read-only, so a cached image never runs old ones, and your gh token comes in as
`GH_TOKEN`.

`inside.sh` asks its questions with [gum](https://github.com/charmbracelet/gum), then has
[`callers.sh`](scripts/setup/callers.sh) fill in the templates with
[mason](https://github.com/felangel/mason) and [`compose.sh`](scripts/setup/compose.sh) write
`compose.yaml`. Those files come first, so the `dependabot.yml` that
[`dependabot.sh`](scripts/setup/dependabot.sh) writes next already watches them. Last,
[`apply.sh`](scripts/setup/apply.sh) sets up GitHub.

If GitHub won't take the ruleset, say with a token that can't manage rulesets, it stops and says
how to import it by hand.

</details>

## Calling it

A package repo calls each workflow from a caller that `setup.sh` writes, with a job pinned to
`@main`, like `uses: LahaLuhem/dartender/.github/workflows/ci.yml@main`. The required checks,
`ci / ok` and `conventions / ok`, take their names from the `ci` and `conventions` jobs.

| Job | Calls | Grants | For |
|---|---|---|---|
| `ci` | `ci.yml` | `contents: read`, `pull-requests: read` | Reading the PR's changed files |
| `conventions` | `conventions.yml` | `contents: read`, `pull-requests: read` | Reading the PR's commits and labels |
| `auto-merge` | `auto-merge.yml` | None | Dependabot's PRs. The App's token does the merging |
| `publish` | `publish.yml` | `contents: read`, `id-token: write` | The OIDC token pub.dev takes instead of a login |
| `changelog` | `changelog.yml` | `contents: read`, `pull-requests: read` | Reading the merged PR. The App's token does the writing |
| `release` | `release.yml` | `contents: read`, `pull-requests: read` | Reading Dependabot's PRs. The App's token does the pushing |

If a caller grants less than a job asks for, the run won't start, even when that job would skip.
The `release` caller runs the `ci` caller first, from a job of its own with the same grants.

The `publish` caller runs on a version tag, whose form depends on how many packages the repo
publishes:

| The repo publishes | Tag | Tag pattern to set on pub.dev |
|---|---|---|
| One package | `1.2.3` | `{{version}}` |
| More than one | `<package>-1.2.3` | `<package>-{{version}}`, on each package |

A tag in the other form fails the run.

The `changelog` caller runs on each push to the default branch. It adds a merged PR's title to the
`CHANGELOG.md` of each published package the PR changed, under the section its `sem-*` label names.

- **A file counts for the deepest package folder holding it,** so a repo of one package gets every
  PR's line.
- **`sem-skip` PRs get no line,** and Dependabot's get theirs at [release](#releasing).
- **To keep a line out of one of the packages,** split the PR, or edit by hand after the merge.

The changelog commits, the releases and the merges of Dependabot's PRs all use the changelog App's
token, since the ruleset lets it past and what it pushes still starts CI. The setup doesn't make
these, so each repo needs:

- the App installed, with write access to contents and pull requests
- its ID in an `APP_ID` variable
- its private key in an `APP_PRIVATE_KEY` secret

A repo's own workflow can use the setup actions here too, after its checkout, like
`uses: LahaLuhem/dartender/actions/setup-flutter@main`. Only the default branch saves their caches,
since one saved anywhere else serves only its own branch and still counts toward the repo's limit.

## Releasing

A release starts from the repo's **Actions** tab: **Release**, then **Run workflow** on the default
branch. Its form asks which part of the version moves, which package where the repo publishes more
than one, and whether it's a dry run. A dry run goes through everything but the push.

The repo's `ci` caller runs first, and no other workflow of the repo's. Once it passes, the release,
for that package:

1. Adds the title of each Dependabot PR since the last release that changed the package's
   `dependencies:`, under Changed. Dev dependencies don't count.
2. Bumps the version with cider, and dates what's under Unreleased as that version.
3. Raises any lower bound the repo's other packages have on it to the new version.
4. Runs `flutter pub get` in the example, where its `pubspec.lock` is tracked, since that pins the
   version.
5. Commits it all as whoever started the run, then runs `dart pub publish --dry-run`.
6. Pushes the commit and the version's tag together, with the changelog App's token.

That tag starts the `publish` caller. The run's summary shows the release notes, a dry run's too.

A release needs a tag for the package's current version, where Dependabot's lines start from, and
something to release, under Unreleased or from Dependabot. In a workspace, a package can't be
released while its lower bound on a sibling is below that sibling's current major, since pub.dev
keeps a published bound for good.

## Raising the SDK floor

[`dart migrate`](https://dart.dev/tools/dart-migrate) raises a package's lowest Dart, the lower
bound of its `environment.sdk`, and makes any fixes the new language version needs. That floor is
a promise to everyone who depends on the package, so it only moves when you decide. Run it from the
repo root, after `flutter pub get`:

| The repo | Run |
|---|---|
| One package with an example | `dart migrate --apply . example` |
| One package without one | `dart migrate --apply` |
| A workspace | `dart migrate --apply`, which raises the root's only. It refuses members, so theirs go by hand |

It goes one minor up, or to `--target-sdk`, and no further than the Dart running it. Then:

- **Read its summary.** A package that fails to migrate still exits 0.
- **Run `flutter pub get` again** where a `pubspec.lock` is tracked, like the example's, since the
  lock records the floor.
- **Land it in a PR of its own**, so its title is the changelog line.

## Workspaces

A repo can be a [pub workspace](https://dart.dev/tools/pub/workspaces) of several packages. The jobs
get a repo's packages from pub, which lists a single package as a workspace of one, so a workspace
needs nothing set up of its own.

| What | In a workspace |
|---|---|
| Format, Analyze and Dependency validator | One run from the root, which covers every package |
| Tests | One run over every package's tests, gated on their combined coverage |
| Dartdoc | Each package that publishes |
| Publish | The package the tag names, see [Calling it](#calling-it) |
| Changelog | Each published package the PR changed, see [Calling it](#calling-it) |
| Release | The package picked in the form, see [Releasing](#releasing) |
| `dependabot.yml` | One `pub` block, at the root, since pub only updates a workspace from there |

Not covered: Flutter workspaces, and a member with an example app of its own.

## Lints

### The analyzer

Every package repo analyzes with one `analysis_options.yaml`, the one in [`lints/`](lints/), so a
lint a new Dart adds or drops gets decided here once. DCM's settings are in it too. A repo takes it
as a dev dependency on `main`, which pub.dev allows:

```yaml
dev_dependencies:
  dartender_lints:
    git:
      url: https://github.com/LahaLuhem/dartender.git
      path: lints
      ref: main
```

Its own `analysis_options.yaml` is then only the include:

```yaml
include: package:dartender_lints/analysis_options.yaml
```

An app inside the repo, like the example, needs the same dev dependency, since it resolves the
include through its own packages. It includes the package itself rather than
`../analysis_options.yaml`, which the dependency validator doesn't count as using it. An app has no
API to document:

```yaml
include: package:dartender_lints/analysis_options.yaml

linter:
  rules:
    public_member_api_docs: false
```

`setup.sh` doesn't write any of this. Where `pubspec.lock` isn't tracked, the next CI run takes
whatever `main` has. A tracked one keeps its revision until Dependabot's weekly bump.

A lint CI should let through goes in the setup's answer for it, like
`deprecated_member_use_from_same_package` while a package's own code and tests still use what it
deprecates. The `ci` caller passes it as `ignored-lints`, and CI ignores it in its own copy of the
root `analysis_options.yaml`, so the IDE still flags it.

### The linters

`lint-checks.json` lists the linters CI runs, each from the
[linterpol](https://github.com/LahaLuhem/linterpol) image, and `setup.sh` writes it. Repos without
their own `.rumdl.toml` or `.yamllint.yaml` get the ones in `actions/lint/defaults/`. A linter only
one repo needs goes in a workflow of that repo's own, since the setup's next run rewrites the file.

CI runs each through the `lint` service in `compose.yaml`, at the version pinned there. To run one
on your machine, from the repo's root:

```bash
docker compose -f .github/compose.yaml run --rm lint rumdl check .
```

A linter from another image, like detekt's `linterpol-jvm`, gets a service of its own next to
`lint`, for that workflow to run.

## Python

A repo's Python goes in one [uv](https://docs.astral.sh/uv/) project at `benchmark/python`, with
its tests in `benchmark/python/tests`. `ci.yml` runs Ruff lint, Ruff format and Pytest there, with
the project's own Ruff and pytest, so both go in its dev dependencies. A `benchmark/python` without
`tests` fails the run, and Python anywhere else goes unchecked.

The coverage gate, which the setup asks for, is off at 0. Above that it needs pytest-cov too, and a
`--cov` in the project's pytest settings, since without one nothing gets measured and anything
passes.

## What's inside

| Path | What |
|---|---|
| `.github/workflows/ci.yml` | The checks a package repo runs on its PRs, its pushes to main and before a release |
| `.github/workflows/conventions.yml` | The rules a package repo's PRs follow |
| `.github/workflows/auto-merge.yml` | Merges a package repo's Dependabot PRs once its required checks pass |
| `.github/workflows/publish.yml` | Publishes a package repo's tagged release to pub.dev |
| `.github/workflows/changelog.yml` | Writes each merged PR's line in the `CHANGELOG.md` of every published package it changed |
| `.github/workflows/release.yml` | Releases a package repo's package from its Actions tab, see [Releasing](#releasing) |
| `.github/workflows/self-test.yml` | Dartender's own CI, weekly too |
| `.github/workflows/self-merge.yml` | Merges dartender's own Dependabot PRs the same way |
| `actions/detect/` | Works out what's in a repo, so `ci.yml` only runs what applies |
| `actions/lint/` | Runs one linter through the repo's `compose.yaml` |
| `actions/check-inputs/` | Fails on a `with:` key the action or workflow behind `uses:` doesn't take |
| `actions/setup-flutter/` | The Flutter from `.fvmrc` with its SDK and pub caches, then `flutter pub get` unless `pub-get` is false |
| `actions/setup-python-uv/` | uv with its cache, then `uv sync --frozen` for the project's Python and locked dependencies |
| `actions/setup-android/` | The JDK for Flutter's Android builds, with the Gradle caches |
| `actions/branch-name/` | Fails on a PR branch that isn't named `<type>/#<issue>-<name>` |
| `actions/commit-conventions/` | Fails on a blank PR description, a merge commit, or an overlong commit subject |
| `actions/sem-label/` | Fails unless the PR has exactly one `sem-*` label, read fresh from the API |
| `actions/gate/` | Fails unless every job a gate waits on succeeded or was skipped |
| `actions/dependabot/` | Fails when the repo's `dependabot.yml` leaves out something for Dependabot to watch |
| `actions/codegen/` | Runs the generators from the repo's `.github/codegen.json`, each in the folder it names |
| `actions/test/` | Tests every package in one very_good run, gated on their combined coverage |
| `actions/dartdoc/` | Fails unless dart doc comes back clean for every package the repo publishes |
| `actions/tag-package/` | Finds the folder of the package a tag publishes |
| `actions/changelog-type/` | Finds the PR a pushed commit came from, and the changelog section its line goes under |
| `actions/changelog/` | Adds that line with cider to each package the PR changed, and commits each through the contents API |
| `actions/release/` | Writes Dependabot's lines, bumps and dates the release, commits it as whoever started the run, and pushes commit and tag together |
| `bricks/callers/` | The templates `setup.sh` fills in for a package repo: its callers, `lint-checks.json` and `renovate.json` |
| `lints/` | The `dartender_lints` package, whose `analysis_options.yaml` every package repo includes, see [The analyzer](#the-analyzer) |
| `scripts/` | The shell the actions run, and the `sem-*` labels in `sem-labels.json` |
| `scripts/setup/` | `setup.sh`, the image it runs in, and what runs there, see [Setting up a repo](#setting-up-a-repo) |
| `test/unit_tests/` | A spec for each script |
| `test/fakes/` | Stand-ins for `gh`, `docker`, `gum`, `mason` and `dart`, and the switches that drive them |
| `test/support/` | What else the specs share, like the throwaway git repos they run against |
| `test/workflow_tests/` | Packages laid out like the real repos, which the self-test runs the workflows against |

## Specs

`test/run.sh` runs the [ShellSpec](https://shellspec.info) specs in Docker the same way CI does.
It hands any arguments to `shellspec`, so `test/run.sh test/unit_tests/detect_spec.sh` runs only
that one. Where specs go and how to write them is in [CODESTYLE.md](CODESTYLE.md#specs).

## Changing things here

Every package repo runs whatever is on `main`, so `main` only moves through PRs that pass
`self-test-ok`. The workflows reach their own actions with `$/`, which pins them to the commit being
run, so a PR tests its own version of everything.

The shared `analysis_options.yaml` has to turn these on or off, which the self-test checks:

| What | New ones turn up |
|---|---|
| Every lint of the Dart in `.fvmrc`'s Flutter | On Renovate's PR, which waits until they're decided |
| Every [free Dart and Flutter rule](https://dcm.dev/docs/rules/?plan=free) of DCM's | On the weekly run, or any PR before it |

- **Name no lint that Dart has deprecated or removed.** The self-test checks this too, since the
  analyzer never warns about one in an included file.
- **Leave `testing` lints off.** Dart calls them temporary and not for general use.
- **Try a new lint in a repo first,** under the include in its own file. Once on here, it turns
  every repo it flags red on the next CI run.

Style for the shell, the specs and the prose lives in [CODESTYLE.md](CODESTYLE.md).

Commits here are [conventional](https://www.conventionalcommits.org), so `git cliff` turns the
history into a changelog. The package repos stick to one changelog entry per PR, which
`changelog.yml` writes as the PR merges, or `release.yml` at release for Dependabot's.
