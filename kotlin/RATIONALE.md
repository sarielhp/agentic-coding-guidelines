# Rationale: Kotlin & Android Engineering Standards

## 1. Why Not Port `java/` Directly

Kotlin and Jetpack Compose are different enough from Swing/Java 21 that copying
the Java rules mechanically creates the exact AI refactoring traps the standards
exist to prevent:

- **Detekt over a custom AST parser:** Kotlin's grammar (trailing lambdas, DSL
  receivers, `when` expressions, `suspend`, extension functions) is far more
  complex than Java's. Maintaining a custom `kotlin-audit` parser adds heavy
  maintenance drag for worse accuracy than Detekt, which runs directly on the
  Kotlin compiler's PSI/AST.
- **`CognitiveComplexMethod` over flat branch counts:** Flat branch counting
  treats six clean guard clauses at the top of a function as equally complex as
  six nested conditionals. Weighting nesting (`1 + depth`) and disabling Detekt's
  `ReturnCount` rewards flat, left-aligned validation.
- **Compose layout lambdas are not control-flow nesting:** A Compose screen is
  inherently nested trailing lambdas (`Scaffold { Box { Column { Row { ... } } } }`).
  Counting structural UI lambdas as nesting failures would force fragmented
  micro-composables that obscure the layout.
- **Cohesive `sealed` files:** Keeping a `sealed interface` alongside its small
  variants in one file makes exhaustive `when` dispatch legible without bouncing
  across seven tiny files.

## 2. Why `return if (...) ... else ...` Stays Banned

Kotlin allows `if` as an expression, which tempts agents into writing
`return if (isTablet) ... else ...`. Keeping the ban enforces two stronger
habits:
1. Flat guard-clause returns keep the happy path at the left margin and avoid
   nested expression branches.
2. UI/layout choices should dispatch exhaustively on an explicit domain type
   (such as `WindowSizeClass` or a sealed layout mode) rather than accumulating
   ad-hoc boolean flags.

## 3. Why Android/Native Rules Matter More Than Micro-Metrics

Intra-function line limits rarely cause an Android PDF reader to crash or feel
broken. The real failure modes are:
- **Off-heap native leaks and thread races:** MuPDF objects allocate C memory
  invisible to ART's garbage collector and are not thread-safe. Forgetting
  `.destroy()` causes silent OOM kills; concurrent access causes native crashes.
- **Swallowed `CancellationException`:** Catching `Exception` in a coroutine
  without rethrowing `CancellationException` breaks structured cancellation and
  leaks background rendering work after a user closes a paper or rotates a tablet.
- **Unbounded bitmap/tile caches:** One high-DPI zoomed tablet page easily
  consumes tens of megabytes; caches need explicit byte limits.
- **Recomposition storms:** Reading rapidly changing gesture/scroll/stylus state
  during composition stalls frame budgets on tablets with high-refresh displays.
- **Form-factor neglect:** Treating tablet layouts as stretched phones (or
  phones as cramped tablets) breaks ergonomics; `WindowSizeClass`-driven layouts
  keep both first-class.

## 4. Controlled Drift

A standard written before real production code gets details wrong. Explicitly
allowing projects to record controlled drift in `AGENTS.md` prevents Cargo-Cult
workarounds (`@Suppress` spam, bloated baselines) and creates a clean feedback
loop for updating `~/prog/standards/kotlin/` from real experience.
