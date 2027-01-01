# Kotlin & Android Engineering Standards

[GUIDELINES.md](GUIDELINES.md) defines cognitive complexity boundaries, Kotlin
and Jetpack Compose rules, coroutine and native/JNI safety, and quality gates.
[RATIONALE.md](RATIONALE.md) explains the design and where this standard
intentionally differs from [Java](../java/GUIDELINES.md).

## Core Limits

| Dimension | Limit | Enforced by |
|---|---|---|
| Cognitive complexity | <= 15 (weights nesting) | Detekt `CognitiveComplexMethod` |
| Nesting depth | <= 4 (keep control flow out of Compose trees) | Detekt `NestedBlockDepth` |
| Method length | Standard <= 110; `@Composable` <= 160; `when` dispatcher <= 200; tests <= 250 | Detekt `LongMethod` + review |
| Parameters | <= 5 (exempt: `@Composable`, `data class`, constructors) | Detekt `LongParameterList` |
| File sizing | Warn > 800; hard limit 1100 (tests 1600) | Review / Detekt `LargeClass` |
| Formatting | `ktlint_official` (`Composable` PascalCase allowed) | Spotless (`ktlint`) |
| Compose hygiene | State hoisting, modifier order, stability, side effects | `io.nlopez.compose.rules:detekt` |
| Android correctness & a11y | API usage, permissions, accessibility, resources | Android Lint (`abortOnError = true`) |

Unlike the Go, Rust, Ruby, and Java standards, there is **no custom
`kotlin-audit` parser**. Detekt runs directly on the Kotlin compiler PSI/AST,
paired with `compose-rules-detekt`, Spotless (`ktlint`), and Android Lint.

## Templates

| File | Purpose |
|---|---|
| [templates/detekt.yml](templates/detekt.yml) | Baseline Detekt `1.23.x` + `compose-rules-detekt` ruleset |
| [templates/editorconfig](templates/editorconfig) | Baseline `ktlint` config allowing PascalCase `@Composable` names |
| [templates/AGENTS_SNIPPET.md](templates/AGENTS_SNIPPET.md) | Drop-in agent prompt block with a Standards Drift Log |

## Controlled Project Drift

Projects adopting this standard **may diverge intentionally** where local
constraints, toolchain pins, or real-world lessons justify it. Record every
divergence in the project's `AGENTS.md` ("Standards Drift Log") with a short
reason so proven improvements can be reconciled back into
`~/prog/standards/kotlin/` later.
