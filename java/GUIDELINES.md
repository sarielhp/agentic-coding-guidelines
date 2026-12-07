# AI Agentic Java Guidelines & Engineering Standards

## 1. Overview & Core Philosophy

This standard establishes principles, cognitive complexity boundaries, and idiomatic modern-Java patterns (Java 21 or later) tailored for human engineers and autonomous AI coding agents.

The core objective is **cognitive clarity, correctness at boundaries, and architectural cohesion**. Lines of code are a secondary proxy; the primary correctness metric is **cognitive complexity** (nesting depth, branch density, and the mental state a reader must track: nulls, exceptions, threads).

---

## 2. Structural Complexity Limits

### Nesting Depth — Hard Limit 4 (Warn at 3)
- No method may exceed **4 levels of control-flow nesting**. Counted structures: `if`, `for`, enhanced `for`, `while`, `do`, `switch` (statement or expression), `try`/`catch`/`finally`, `synchronized`, and **lambda bodies**.
- An `else if` chain stays at the level of its first `if`; a plain `{ }` block adds nothing.
- Methods of anonymous and local classes are measured on their own and add nothing to the enclosing method.
- Flatten with guard clauses, early `return`/`continue`, and extracted cohesive helpers.

### Decision Points — Hard Limit 15
- A standard method may contain at most **15 decision points**: each `if` (including the `if` of an `else if`), loop, `catch`, conditional `?:`, and `case ... when` guard.
- **Flat Switch Exemption**: a `switch` counts as **1** however many cases it has. Cases that delegate to named helpers do not add; a nested `if` inside a case counts normally.
- Boolean operators (`&&`, `||`) do not count; keep conditions readable by naming them (`boolean expired = ...`).
- **Builders & Dispatchers**: up to 20 decision points.

### Parameters — Hard Limit 5
- At most **5 parameters** per method (overrides and constructors exempt). More parameters mean a missing type: introduce a `record`.

---

## 3. Method Sizing — Cognitive Tiering

Sizes count **code lines** from the declaration (its first annotation) to the closing brace; blank and comment-only lines do not count.

| Tier | Method Type / Naming Patterns | Comfort Range | Soft Warn | Hard Limit |
|---|---|---|---|---|
| **Standard Logic** | Domain logic, calculations, transformations, algorithms | 20–60 lines | 80 lines | **110 lines** |
| **Builders / UI Layout** | Constructors, `build*`, `create*`, `init*`, `layout*`, `render*`, `generate*`, Swing panel construction, CLI option specs (depth ≤ 3) | 40–100 lines | 120 lines | **160 lines** |
| **Event & Switch Dispatchers** | `handle*`, `dispatch*`, `execute*`, `route*`, `actionPerformed` with flat `switch` arms that delegate (depth ≤ 2) | 50–120 lines | 150 lines | **200 lines** |
| **Tests** | `@Test`, `@ParameterizedTest`, `test*`, and every method in test sources | 50–150 lines | 180 lines | **250 lines** |

Java is more verbose than Go or Rust (types, `final`, annotations, Swing listener wiring), but these tiers already absorb that: do not raise them per project without a written reason.

---

## 4. Java Style, Ergonomics & Quality Rules

### Formatting
- All code is formatted with **google-java-format** (2-space indentation, 100 columns). Formatting is never discussed in review and goes in its own commit.
- One top-level type per file; no wildcard imports; braces on every control statement.

### Control Flow & "Line of Sight"
- **Left-Aligned Happy Path**: validate inputs and boundary conditions first, return early, keep the main path at the left margin.
- **No `else` After Terminal Statements**: if a branch ends in `return`, `throw`, `break`, `continue`, or `yield`, the `else` is forbidden; dedent the rest. (`x = c ? a : b` and switch expressions are fine.)
- **Loop Filtering via `continue`** at the top of loops instead of wrapping the body in a conditional.
- **Switch over chains**: prefer a `switch` with arrow labels (`case X ->`) to long `if`/`else if` chains; never use fall-through `case X:` blocks.

### Modern Types: Records, Sealed Hierarchies, Pattern Matching
- **Records** for immutable data carriers (results, events, options, parameter bundles). No hand-written getter/setter beans for plain data.
- **Sealed interfaces** for closed alternatives (a validation result, an edit command, a document node). Switch over them with **pattern matching**; the switch must be **exhaustive without `default`**, so adding a subtype breaks the build where it must be handled.
- **Enums** for closed sets of constants; `EnumMap`/`EnumSet` instead of maps keyed by them.
- Use `instanceof` patterns (`if (n instanceof Figure f)`) rather than cast-after-check.
- `var` only where the type is obvious from the right-hand side.

### Null Policy
- Annotate API boundaries with **JSpecify** (`@NullMarked` packages, `@Nullable` where null is allowed). Everything unannotated in a `@NullMarked` package is non-null.
- **Wrap untyped third-party APIs** (PDFBox, veraPDF, Swing models) in a thin adapter that converts their nullable results immediately: a missing dictionary entry becomes `Optional`, an empty list, or a domain error. Null never travels past the adapter.
- `Objects.requireNonNull(arg, "name")` at public entry points that receive objects from outside.
- **`Optional` only as a return type.** Never as a field, parameter, or collection element; never call `Optional.get()` without a preceding check (use `orElseThrow`, `map`, `ifPresent`).
- Return empty collections, never `null`.

### Exceptions
- **No empty `catch`**: handle, wrap, or rethrow. A deliberately ignored exception has a comment explaining why it is benign.
- **No catching `Exception`, `Throwable`, `RuntimeException`, or `Error`** except at a documented boundary (thread or task entry, top of `main`, event-dispatch entry, plugin isolation) marked `// boundary: <reason>` on the `catch` line or the line above. Never catch `InterruptedException` without restoring the flag (`Thread.currentThread().interrupt()`).
- **Checked vs unchecked**: use checked exceptions for recoverable conditions the caller must handle (I/O, malformed input files); unchecked for programming errors. Wrap low-level exceptions with context (`new DocumentException("cannot read page " + n, e)`); always pass the cause.
- **try-with-resources is mandatory** for every `AutoCloseable` (`PDDocument`, streams, readers, executors). Never close in `finally` by hand.
- Do not use exceptions for ordinary control flow.

### Immutability & State
- Fields are `final` unless mutation is the point. Prefer immutable value objects (records) and defensive copies (`List.copyOf`, `Map.copyOf`) at boundaries.
- No mutable static state except caches behind a clearly synchronized or confined API.
- No public mutable fields; keep visibility as narrow as possible (package-private by default).

### Concurrency
- Use executors (`Executors.newVirtualThreadPerTaskExecutor()` for blocking I/O, a bounded pool for CPU work) and `CompletableFuture`; never create raw `Thread`s in application logic.
- Never `synchronized` on a publicly reachable object (including `this` of a public class); use private lock objects or `java.util.concurrent` locks. Avoid holding locks around blocking I/O (virtual-thread pinning).
- Shared mutable state is confined to one thread or guarded by one documented lock; prefer immutable messages between threads.
- Support cancellation: long tasks check `Thread.interrupted()` or a cancellation token.

### Swing / Desktop UI
- **Event Dispatch Thread rule**: create and touch Swing components only on the EDT (`SwingUtilities.invokeLater`). Never block the EDT: rendering, parsing, validation, and file I/O run in background tasks (`SwingWorker` or an executor) that publish results back with `invokeLater`.
- **Accessibility is mandatory**: every interactive component has an accessible name (`getAccessibleContext().setAccessibleName(...)` or a `JLabel.setLabelFor` association) and, where useful, a description; every action has a keyboard path (mnemonics, accelerators, focus traversal); state is never conveyed by colour alone; the UI honours the platform font scaling and high-contrast themes.
- Build UI in `build*`/`create*`/`layout*` methods (builder tier); keep listeners thin: they delegate to named actions (`Action` objects) that hold the logic.
- Keep models (`TableModel`, `TreeModel`, document state) independent of Swing so they can be tested headless.

### Logging and Output
- Library code logs through `System.Logger` (or `java.util.logging`); it never writes to `System.out`/`System.err`. Command-line entry points print in `main` or in a class marked `// java-audit: allow-stdout`.
- Log messages carry context (file, page, object id), not just "failed".

### Project Layout & Dependencies
- **Gradle** (Kotlin DSL) with the **Gradle wrapper** committed; multi-module projects split by architectural responsibility (`core`, `render`, `validate`, `gui`, `cli`, ...). Within a module, **package by feature**, not by layer.
- Java Platform Module System (`module-info.java`) for modules that publish an API; it documents and enforces boundaries.
- Dependencies in a **version catalog** (`gradle/libs.versions.toml`), with **dependency locking** (`gradle.lockfile`) and **dependency verification** (`gradle/verification-metadata.xml`). No dynamic versions (`+`, `latest.release`).
- Target the release with `--release` (toolchain), never by whatever JDK happens to be installed.

### Testing Strategy
- **JUnit 5** (Jupiter); AssertJ is optional for readable assertions. One behaviour per test method; descriptive names (`rejectsUntaggedFigureWithoutAlt`).
- Tests live in `src/test/java`, in the **same package** as the class under test (package-private access without widening visibility). Test class `FooTest` for `Foo`.
- **Golden files** (`src/test/resources/golden/...`) for reports and rendered text; regenerate deliberately, never automatically on failure.
- `@ParameterizedTest` for tables of cases; property-based tests (jqwik) where invariants matter.
- No sleeps for synchronization; use latches, futures, or `Awaitility`-style polling with timeouts.
- Swing tests run headless-safe logic; UI tests that need a display are tagged and run separately.

### Temporary Files
- Create temporary files and directories under `<java.io.tmpdir>/<user>/<project>/<purpose>/` (`0700`) with an explicit base: `Files.createTempFile(base, prefix, suffix)`, `Files.createTempDirectory(base, prefix)`. Make that base in **one helper**, the only place that reads `java.io.tmpdir` (`// tmp-exempt: the helper`); see the standards README, "Temporary and cached files".
- Never call `File.createTempFile(prefix, suffix)`, `Files.createTempFile(prefix, suffix)`, or `Files.createTempDirectory(prefix)` without a directory, and never name a literal `/tmp` path.
- Tests use JUnit's `@TempDir`. Java ignores `TMPDIR`, so the test task points `java.io.tmpdir` into the tree (`systemProperty("java.io.tmpdir", ...)` in Gradle) to keep tests out of the system temporary directory.
- A file reused across runs to save work is a cache, not a temporary file: it goes under `$XDG_CACHE_HOME/<project>/` (default `~/.cache/<project>/`), is removed by the project's own policy, and holds nothing that cannot be recreated.

### CLI Ergonomics & Anti-Bloat
- **One Canonical Interface**: no hidden commands, legacy shims, or unadvertised aliases.
- **Concise Help Output**: short help (`-h`) fits a 20-line terminal; details belong in `--help` or the manual.
- Exit codes are documented (0 success, 1 findings/failure, 2 usage or internal error).

---

## 5. Anti-Decomposition Rules for Agents

When refactoring methods that exceed complexity or line limits, AI agents must follow strict decomposition discipline:

1. **No Artificial Continuation Helpers**: never extract `processPart2()`, `handleStepB()`, `runRemainder()`. Every helper has one cohesive, domain-named responsibility (`parseStructTree`, `mapFailureToRegion`, `buildToolbar`).
2. **No Parameter Dumping**: do not extract a helper that needs more than 4 parameters or a grab-bag holder object just to share local state. Keep linear code in place and simplify with guard clauses, or introduce a meaningful `record`.
3. **No Ceremony Classes**: do not satisfy a limit by inventing `*Manager`, `*Helper`, `*Util`, `AbstractXFactory`, or single-implementation interfaces. An interface needs two implementations or a real seam (tests, plugins).
4. **No Field Smuggling**: do not turn locals into instance fields so a helper can reach them; that hides data flow and breaks thread confinement.
5. **No Silent Swallowing to Pass a Gate**: never wrap code in `try { ... } catch (Exception e) {}` or return `null`/`Optional.empty()` to make a compiler or analyzer error disappear.
6. **Decompose in Place First**: extract private helpers in the same class before creating new classes or files. Never split a file across a method body.

---

## 6. File Sizing Guidelines

- **Comfort Metric (300–700 lines)**: methods within their limits keep classes naturally in this range.
- **Warning Threshold (800 lines)**: soft warning; look for a second responsibility to split out.
- **Hard Limit (1100 lines)**: production code hard limit; decompose the class by responsibility.
- **Test File Allowance (1600 lines)**: test sources (`src/test/`, `*Test.java`, `*Tests.java`, `*IT.java`) get a higher limit for fixtures and case tables.
- **Exemption**: static lookup tables and generated data carry an explicit `// java-audit: allow-long-file` line; a file name never exempts a file.
- One top-level type per file; nested types only when they are private implementation details of their host.

---

## 7. Quality Gates and Enforcement Tooling

`java-audit` parses every Java source with the JDK's own parser (module `jdk.compiler`; a JDK, not a JRE, is required) through `bin/java-ast-metrics.java`, and enforces the limits of sections 2, 3 and 6 together with these idiom and trap rules:

| Rule | Severity | Fires on |
|---|---|---|
| `empty-catch` | trap | a `catch` block with no statement and no comment |
| `generic-catch` | trap | catching `Exception`, `Throwable`, `RuntimeException`, or `Error` without `// boundary:` |
| `tmp-file` | trap | temporary files without a directory, `"java.io.tmpdir"` outside tests, a literal `/tmp` path (unless `tmp-exempt:`) |
| `else-after-terminal` | warn | `else` after a branch ending in `return`/`throw`/`break`/`continue`/`yield` |
| `optional-field`, `optional-parameter` | warn | `Optional` used as a field or parameter type |
| `system-out` | warn | `System.out`/`System.err` in production code outside `main` and unmarked files |

Without `--strict` the audit only reports; with `--strict` any method or file over its hard limit and any finding fails. Parse errors always fail. Gates run `java-audit --strict`.

`java-static-analysis` runs Checkstyle (`templates/checkstyle.xml` or the project's `config/checkstyle/checkstyle.xml`), PMD 7 (`templates/pmd-ruleset.xml` or `config/pmd/ruleset.xml`), and osv-scanner on the dependency lockfiles by default; `--spotbugs` analyzes compiled classes and `--format` checks google-java-format. Explicit flags select only those checks. Missing analyzers and failed checks always exit nonzero; nothing is installed by a check. `java-install-tools` bootstraps pinned analyzer versions into a user-owned prefix when separately authorized.

| Gate | Runs |
|---|---|
| Fast (every commit) | format check, compile with `-Xlint:all -Werror`, `java-audit --strict`, Checkstyle, PMD, unit tests |
| Full (every release) | fast gate plus SpotBugs on the built classes, osv-scanner, integration and UI tests |

Lifecycle scripts (`tools/build`, `tools/gate`, `tools/commit`, `tools/bump`, ...) as provided for Go, Rust, Ruby and Julia are not yet available for Java; see [README.md](README.md).
