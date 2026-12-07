# Java engineering standards and tooling

[GUIDELINES.md](GUIDELINES.md) defines architecture, cognitive limits, idioms, and quality gates for Java 21 or later. [RATIONALE.md](RATIONALE.md) explains the design. The limits match the Go and Rust standards: nesting depth ≤ 4, decision points ≤ 15 (a switch counts once), method tiers of 110/160/200/250 code lines, files 800/1100 (tests 1600).

## Tools

| Tool | Purpose |
|---|---|
| `bin/java-audit` | Sizing, depth, decision-point, parameter and idiom/trap auditor (Ruby CLI). |
| `bin/java-ast-metrics.java` | Metrics extractor run by `java-audit` with the JDK's own parser (`jdk.compiler`); needs a JDK 21+, no extra packages. |
| `bin/java-static-analysis` | Checkstyle, PMD and osv-scanner by default; `--spotbugs`, `--format` on request. |
| `bin/java-install-tools` | Separately authorized bootstrap of pinned analyzer versions into a user-owned prefix. |
| `bin/analysis_support.rb` | Required support library; keep it beside the wrappers. |

Run them by absolute path or explicitly authorize symlink installation into `~/bin`; this workflow does not install them automatically.

```bash
~/prog/standards/java/bin/java-audit --strict            # current directory
~/prog/standards/java/bin/java-audit --strict core/src   # selected paths
~/prog/standards/java/bin/java-static-analysis           # checkstyle, pmd, osv
~/prog/standards/java/bin/java-static-analysis --spotbugs --classes core/build/classes/java/main
```

`java-audit` options mirror `rust-audit`: `--max`, `--soft`, `--max-func`, `--builder-max`, `--dispatcher-max`, `--test-func-max`, `--max-depth`, `--max-branches`, `--max-params`, `--include-tests` (production limits for tests), `--strict`, `-q`. It scans `*.java` below the given paths, skipping `build/`, `.gradle/`, `out/`, `target/`, `bin/`, `.git/` and git-ignored files. Without `--strict` it reports and exits 0; with `--strict` any violation or finding exits 1; parse errors always exit 1; usage and internal errors exit 2. It uses `$JAVA_HOME/bin/java` when `JAVA_HOME` is set.

## Analyzer configuration

`java-static-analysis [directory]` uses the project's `config/checkstyle/checkstyle.xml` (or `config/checkstyle.xml`) and `config/pmd/ruleset.xml` (or `config/pmd.xml`) when present, otherwise [templates/checkstyle.xml](templates/checkstyle.xml) and [templates/pmd-ruleset.xml](templates/pmd-ruleset.xml). Source roots are the `src` directories outside build output. `--osv` requires a dependency lockfile (`gradle.lockfile`; enable Gradle dependency locking). `--spotbugs` analyzes `**/build/classes/java/main` or the directories given with `--classes`. Analyzers are looked up on `PATH` and in `$JAVA_STANDARDS_HOME/bin`.

| Analyzer | Command used |
|---|---|
| Checkstyle 10+ | `checkstyle -c CONFIG SRC...` |
| PMD 7 | `pmd check --no-progress --no-cache -f text -R RULESET -d SRC...` |
| osv-scanner 2 | `osv-scanner scan source -r ROOT` |
| SpotBugs 4 | `spotbugs -textui -exitcode -effort:max -medium CLASSES...` |
| google-java-format | `google-java-format --dry-run --set-exit-if-changed FILES...` |

`java-install-tools` installs google-java-format 2.0.0, Checkstyle 14.5.0, PMD 7.30.0, SpotBugs 4.10.5 and osv-scanner 2.7.1 from their GitHub releases into `PREFIX/opt/` with launchers in `PREFIX/bin/` (default prefix `~/.local/share/standards-java`, or `$JAVA_STANDARDS_HOME`). It never uses sudo and refuses a prefix whose `bin` is `~/bin` or `~/.local/bin`. `--list`, `--dry-run` and `--check-only` change nothing.

## Templates

`templates/` holds `checkstyle.xml`, `pmd-ruleset.xml`, and [AGENTS_SNIPPET.md](templates/AGENTS_SNIPPET.md) for project agent instructions. Copy the configuration files into `config/checkstyle/` and `config/pmd/ruleset.xml` to adapt them per project.

**Not yet provided**: the repository lifecycle templates the other languages have (`tools/build`, `lint`, `test`, `gate`, `check`, `snapshot`, `commit`, `bump`, `install`, `release`, with `settings.rb`, `tooling.rb`, `tmp_space.rb` and a Gradle-specific `language.rb`). They will be added together with the first Java project (Voxilore), so the Gradle integration is designed against a real build. Until then, run the Gradle wrapper and the tools above directly.

## Tests

`../test/java_audit_test.rb` exercises `java-audit` and its metrics helper on small Java fixtures (needs a JDK 21+ on `PATH`; skipped otherwise). `../test/java_static_analysis_test.rb` exercises `java-static-analysis` and `java-install-tools` with stub analyzers; it downloads and installs nothing.

```bash
rtk proxy ruby test/java_audit_test.rb
rtk proxy ruby test/java_static_analysis_test.rb
```
