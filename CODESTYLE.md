Style for the shell in `scripts/` and `test/`, the CI YAML, the brick templates, and the prose. The
checks enforce most of it, so this is mostly the part they can't see.

## Shell

- **ShellCheck runs with every optional check on.** [`.shellcheckrc`](.shellcheckrc) is the only
  place its rules get configured. Fix a finding before reaching for a disable, and give any disable
  its reason on the same line.
- **Anything with a branch or a loop goes in a script,** never a `run:` block, so it can have a
  spec.
- **Bash 5, with no workarounds for macOS's 3.2.** CI and the spec image run 5, and
  [`scripts/setup/common.sh`](scripts/setup/common.sh) stops anything older on a laptop.
- **Setup scripts talk through `common.sh`'s `info`, `success` and `error`,** so they all read the
  same and their errors land on stderr.
- **Setup scripts leave alone what's already set, and say so,** so running them again is always
  safe.

## Specs

[ShellSpec](https://shellspec.info), one `*_spec.sh` per script. `test/` splits by kind of test
first, so specs live in `test/unit_tests/`, in the same spot as the script has under `scripts/`.
The packages the self-test runs `ci.yml` against live in `test/workflow_tests/`, each laid out like
a real package repo.

- **Specs start with `# shellcheck shell=bash`,** since they have no shebang. ShellCheck can't see
  that ShellSpec sets its `SHELLSPEC_*` variables, so a spec using them disables SC2154 on line 2.
- **Each `Parameters` block gets a `Describe` of its own.** Blocks in one group pile their rows up,
  and nested groups inherit them.
- **A setup script's spec covers each thing it sets three ways:** missing, different, and already
  set. The last one catches a write that didn't need to happen.
- **Fixtures come from the tool that makes real packages** (`flutter create`, `dart create`,
  `uv init`), and change only where a job needs it, so CI gets tested on what a package repo has.
  That includes the [shared lints](README.md#the-analyzer), taken by path so a PR's run analyzes
  with its own version, and `dart fix` for what they flag.

### What to test

- **Test the script, not the tools it runs.** What `jq`, pub, cider or mason does by itself is its
  authors' to test. Test what the script adds on top, like what it asks them or the order it does
  things in.
- **An example pins a behaviour whoever uses the script would agree with,** said as a sentence. A
  value that only carries it (a default, a log line, a label's name) isn't one: compare against its
  source or the state before.
- **A guarantee the design rests on is a behaviour too,** even when no run shows it breaking: the
  codegen repair never pushes to the default branch.
- **One behaviour, one example.** A check another example already makes goes, and one that 2
  examples share moves into an example of its own. Each `Parameters` row takes a branch no other row
  does.
- **Assert what the run does, not how it words it,** unless 2 messages mean different things.
- **Prove an example can fail.** Break what it guards, watch it go red, put it back.
- **An example asserting that nothing happened needs the same in reverse.** Break the mechanism
  itself and watch it go red, or it passes just as happily when the script never worked at all.

## CI YAML

- **One command per step, no `run: |` blocks,** so a run reads step by step in the log.
- **Write out every input we rely on, defaults included,** so a new major that changes a default
  can't quietly change what runs. The input check catches one that got renamed.

## Brick templates

The callers in [`bricks/callers/`](bricks/callers/), which
[mason](https://github.com/felangel/mason) fills in.

- **`{{{ }}}` for strings.** `{{ }}` escapes them for HTML, so `lib/a` would come out as
  `lib&#x2F;a`.
- **A template that needs `${{ }}` switches its tags.** mason takes `${{ github.ref }}` for one of
  its own and leaves only `$`. So `{{=<% %>=}}` goes at the end of the header line, where it leaves
  no trace, and strings become `<%&name%>`, like in the changelog caller.
- **A template that switches needs a `${{ }}` without `=`, `,` or `;` in it.** mason only renders
  a file holding a tag like that, and the switch has an `=`, so without one the file gets copied
  as it is, `<% %>` tags and all.
- **An optional block gets a boolean of its own, with its tags inline.** A section renders for any
  string, the empty one too, and a line holding only a tag comes out blank instead of going away.
  An empty list renders nothing, so it needs no boolean.
- **A list goes in as a JSON array, and comes out one item per line.** mason takes
  `--packages '["a","b"]'` as a list, and anything else as one item, a comma-separated string too.
  A `[a, b]` flow list of a workspace's packages can run past ryl's line length.
- **`callers.sh` passes every variable.** mason asks for a missing one, which fails without a
  terminal, and it doesn't check a value against its type.

## Comments

- **Why, not what.** The line underneath already says what it does.
- **At the call site, one or two lines.** Anything longer is rationale and belongs in prose.
- **Delete by default.** Keep a comment only if a reader would get something wrong without it.

## Prose

Comments, READMEs, docs, commit and PR text. The voice reference is <https://noslopgrenade.com/>.

- **Answer first, then stop.** Keep it informal and plain, no buzzwords.
- **Tables, lists and `<details>` where they fit.** They should cut the word count, not add to it.
- **Point at the source instead of copying a value** that a file or command already holds.
