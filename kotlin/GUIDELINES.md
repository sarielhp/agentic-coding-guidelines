# AI Agentic Kotlin & Android Guidelines

## 1. Overview & Core Philosophy

This standard establishes cognitive complexity boundaries, Kotlin and Jetpack
Compose conventions, coroutine and native/JNI safety rules, and automated
quality gates for human engineers and autonomous AI coding agents.

**Primary goal:** cognitive clarity, lifecycle/memory correctness, and
architectural cohesion — not arbitrary line caps. Enforcement uses real
compiler-backed analyzers (**Detekt**, **`io.nlopez.compose.rules:detekt`**,
**Spotless / `ktlint`**, and **Android Lint**) rather than a hand-rolled AST
parser.

---

## 2. Structural Complexity & Tiered Sizing

- **Nesting depth <= 4** (`NestedBlockDepth`): flatten with guard clauses and
  early returns. Keep branching logic out of Jetpack Compose layout lambdas.
- **Cognitive complexity <= 15** (`CognitiveComplexMethod`): weights nesting
  (`1 + depth`), unlike flat branch counts. Detekt's `ReturnCount` is **disabled**
  so flat guard-clause validation is never penalized.
- **Method length tiers (code lines):**
  - Standard logic: <= **110** lines (comfort: 20–60).
  - Declarative `@Composable` UI builders: <= **160** lines (keep control flow minimal).
  - Exhaustive `when` dispatchers: <= **200** lines (flat arms delegating to named helpers).
  - Tests: <= **250** lines.
- **Parameters <= 5** (`LongParameterList`): exempt `@Composable` functions and
  `data class` / constructors. For standard logic, group >5 related parameters
  into an immutable `data class`.
- **File sizing:** comfort 300–700 lines, soft warn 800, hard limit 1100
  (tests 1600).
- **Cohesive multi-type files are encouraged:** keep a `sealed interface`
  together with its small `data class` / `data object` subtypes in one file
  instead of scattering tiny one-type files.

---

## 3. Control Flow, Types & Error Handling

### Left-Aligned "Line of Sight"
- Validate preconditions first and return early (`if (invalid) return ...`).
- **No `else` after terminal statements** (`return`, `throw`, `break`,
  `continue`). Dedent the happy path.
- **Ban `return if (...) ... else ...`:** use flat guard-clause returns or an
  exhaustive `when` over an explicit domain type, enum, or sealed hierarchy
  (never ad-hoc boolean flags like `isTablet`).

### Types & Null Safety
- **Exhaustive `when` without `else`** on `sealed` hierarchies and `enum class`
  so adding a new variant breaks the build everywhere it must be handled.
- **Non-null by default:** do not use `java.util.Optional` in Kotlin APIs.
- **No `!!` in production code** (`UnsafeCallOnNullableType`); handle absence
  explicitly with safe calls, Elvis (`?:`), `requireNotNull`, or guard clauses.
- **Isolate untyped/nullable Java, JNI, and Android APIs** in thin adapters
  that normalize nulls into domain types or explicit errors at the boundary.

### Exceptions
- **No empty `catch` blocks** and **no swallowed exceptions** (`EmptyCatchBlock`,
  `SwallowedException`).
- **No catching `Exception`, `Throwable`, `RuntimeException`, or `Error`**
  (`TooGenericExceptionCaught`) except at a documented boundary marked
  `// boundary: <reason>` (e.g., process/worker entry, host-JVM native library
  fallback).
- **Never swallow `CancellationException`** in coroutines: always rethrow it so
  structured cancellation propagates.

---

## 4. Coroutines & Structured Concurrency

- **No `GlobalScope`** (`GlobalCoroutineUsage`): launch work inside
  `viewModelScope`, `lifecycleScope`, or an explicitly owned `CoroutineScope`.
- **Inject `CoroutineDispatcher`** (`InjectDispatcher`) so async code is
  deterministic and testable.
- **Never block `Dispatchers.Main`:** file/SAF/network I/O runs on
  `Dispatchers.IO`; CPU-bound parsing/pixel math runs on `Dispatchers.Default`.
- **Single-thread confinement for non-thread-safe native engines** (e.g.,
  MuPDF): route all calls through a dedicated single-thread dispatcher or guard
  with a `Mutex`.
- **Cooperative cancellation:** long loops check `ensureActive()` or `yield()`.

---

## 5. Android, Jetpack Compose & Native/JNI Hygiene

### Jetpack Compose
Enforced automatically by **`io.nlopez.compose.rules:detekt`**:
- **Hoist state:** pass immutable `@Immutable` UI state down and event lambdas
  up. Keep business logic in ViewModels or pure Kotlin classes.
- **Modifier convention:** reusable composables accept `modifier: Modifier = Modifier`
  as the first optional parameter and apply it once to the root layout.
- **No heavy allocations in composition:** never construct `Bitmap`, `Paint`,
  regexes, or native PDF objects directly inside composable bodies.
- **Defer rapid state reads:** read scroll, pinch-zoom, and stylus ink state in
  layout/draw phases (`graphicsLayer`, `Canvas`) rather than triggering full
  recomposition every frame.

### Adaptive Layouts & Accessibility
- **Design for both compact phones and expanded tablets** using
  `WindowSizeClass` / explicit layout modes rather than scattered screen-size
  boolean checks.
- **Accessibility is mandatory:** provide TalkBack `contentDescription` on
  interactive controls/icons, `heading()` semantics on section titles, `>= 48dp`
  touch targets, logical focus traversal, and state never conveyed by color alone.

### Native / Off-Heap Memory (MuPDF, NDK, Rust `.so`)
- Native handles (`Document`, `Page`, `Pixmap`, `DisplayList`, Rust pointers)
  hold off-heap memory invisible to ART's GC. Wrap them in `Closeable` /
  `.use {}` with deterministic `.destroy()` or `close()`.
- Bound bitmap/tile LRU caches explicitly to prevent OOM kills on high-DPI
  tablets.
- Never hold `Activity` / `View` / `Context` references beyond their lifecycle.

### Storage & Temporary Files
- **Android app code:** use `context.cacheDir`, `context.filesDir`, and SAF
  URIs — never `/tmp`.
- **Host-side scripts (`tools/`):** place scratch files under
  `<tmpdir>/<user>/<project>/` (never directly in `/tmp`).

---

## 6. Anti-Decomposition Rules for Agents

1. **No artificial continuation slicing:** never split a linear function into
   `part1` / `part2` / `handleRemainder`. Every helper owns one domain concept.
2. **No parameter dumping:** do not extract helpers requiring >4 local variables
   just to hit a line count; simplify with guard clauses or a `data class`.
3. **No ceremony classes:** avoid `*Manager`, `*Helper`, `*Util`, and
   single-implementation interfaces without a real seam (tests/plugins).
4. **No state smuggling:** do not promote local variables into mutable fields so
   a helper can read them.
5. **No silent swallowing to pass a gate:** never add empty `catch` blocks,
   blanket `@Suppress`, or baseline expansions to hide new findings.
6. **Decompose in place first** before creating new files.

---

## 7. Testing & Quality Gates

- **Fast JVM unit tests:** keep pure Kotlin domain logic (geometry, margin
  trimming, column detection, jump stack, color matrices, state reducers) free
  of Android/native calls so tests run in seconds on the host JVM.
- **Robolectric Compose UI tests:** cover **both** phone and tablet screen
  qualifiers and verify accessibility semantics.
- **Instrumented tests (`androidTest`):** verify real native/JNI behavior,
  rendering, SAF persistence, ink/annotation round-tripping, and lifecycle
  behavior on emulators/devices — no mock theater.
- **Fail-closed fast gate:** Spotless (`ktlint`), Detekt +
  `compose-rules-detekt`, Android Lint (`abortOnError = true`), JVM unit tests,
  and debug APK assembly. Missing analyzers fail the build; never skip silently.

---

## 8. Controlled Project Drift

Projects may diverge intentionally from this baseline when platform constraints,
Android Studio compatibility, or library realities require it. Every divergence
must be recorded in the project's `AGENTS.md` ("Standards Drift Log") with its
rationale and revisit trigger so proven improvements can be fed back into
`~/prog/standards/kotlin/`.
