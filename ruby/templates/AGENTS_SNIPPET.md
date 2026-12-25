## Ruby Tooling and Authorization

Follow the Ruby [GUIDELINES](~/prog/standards/ruby/GUIDELINES.md) and
[RATIONALE](~/prog/standards/ruby/RATIONALE.md). Read `tools/settings.rb` for this
project's artifact layout, checks, version mode, and declared installation targets.

Use the exact command forms when applicable:

| Command | Use |
|---|---|
| `tools/build` | Repository-local build |
| `tools/gate` or `tools/check` | Fast gate; add `--full` for release verification |
| `tools/lint` | Static feedback |
| `tools/snapshot [message]` | Local checkpoint without gate/push |
| `tools/commit [--full] <message>` | Requested gated local commit |
| `tools/bump [major\|minor\|patch]` | Requested version bump and verified push |
| `tools/bump --resume` | Resume an inspected failed push without bumping again |
| `tools/install` | Requested installation to declared targets |
| `tools/release [--no-install] <message>` | Requested release; installs to the declared targets via tools/install unless `--no-install` |

Run routine build, lint, test, and gate checks for authorized work. Existing
command approval allows execution; it does not authorize unrelated commits,
releases, installations, or changes outside the task. Reuse authorization already
given in the session. Keep sandboxing and manual approval review enabled; these
scripts do not change approval settings or writable roots. Bootstrap analysis
tools separately when authorized. Never enlarge a baseline to hide a new finding.

Create every temporary file under `<tmpdir>/<user>/<project>/` (standards README,
"Temporary and cached files"): through `ProjectTmp` (`tools/tmp_space.rb`) in Ruby, or the
language's call with an explicit base under that tree. Never use the system
temporary directory directly or name a literal `/tmp` path; the gate rejects it
unless the line says `tmp-exempt: <reason>`. Files reused across runs are caches,
not temporary files: put them under `$XDG_CACHE_HOME/<project>/`.
