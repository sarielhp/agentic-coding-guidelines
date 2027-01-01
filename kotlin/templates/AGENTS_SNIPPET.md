## Kotlin & Android Engineering Standards

- **Guidelines**: Follow `~/prog/standards/kotlin/GUIDELINES.md` for cognitive
  limits (depth <= 4, cognitive complexity <= 15, standard methods <= 110 lines,
  `@Composable` <= 160, dispatchers <= 200, tests <= 250), flat guard-clause
  returns (no `else` after terminal statements, no `return if (...) ... else ...`),
  coroutines/cancellation rules, Compose discipline, and native/JNI safety.
- **Rationale**: Consult `~/prog/standards/kotlin/RATIONALE.md` for design
  reasoning and why custom `kotlin-audit` tooling is intentionally replaced by
  Detekt + `io.nlopez.compose.rules:detekt` + Spotless (`ktlint`) + Android Lint.
- **Controlled Drift**: This project is allowed to diverge from
  `~/prog/standards/kotlin/` when local constraints justify it. Record every
  intentional divergence in the **Standards Drift Log** below (and reconcile
  proven improvements upstream later).

### Standards Drift Log

- *(None yet — record rule, reason, and revisit trigger when diverging.)*
