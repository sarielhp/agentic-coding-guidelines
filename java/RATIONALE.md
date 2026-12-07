# Philosophy & Rationale: AI Agentic Java Engineering Standards

## 1. Why Written Rationale Matters

Rules without reasons degrade into cargo-cult constraints that humans and agents game rather than respect. This document records the reasoning behind `GUIDELINES.md`: the cognitive-load model shared with the Go, Rust, Ruby and Julia standards, and the failure modes that are specific to Java and to agents writing Java.

---

## 2. The 80-Line Paradox in Java

A naive line cap fails in Java for the same reason it fails in Go: an agent slices a coherent 120-line method into `process()` and `processRest()`, and the second half needs six locals from the first. Java adds two worse escape hatches:

1. **Field smuggling**: the agent turns the locals into instance fields so the helper can reach them. The method shrinks, but its data flow is now hidden in object state, the class is no longer thread-confined, and every other method can observe half-computed values.
2. **Ceremony classes**: the agent extracts a `ProcessingContext`, a `ProcessingHelper` and an `AbstractProcessorFactory`. Line counts drop; the number of places a reader must visit to understand one operation triples.

Both make the code worse while making the metric better. Lines are therefore a **tiered upper bound**; the correctness boundaries are **nesting depth (≤ 4)** and **decision points (≤ 15)**, which measure what a reader must hold in their head.

---

## 3. How Java Differs from Go and Rust

### Verbosity and the Tiers
Java spends lines on types, `final`, annotations, imports, and listener wiring. The tiers are nevertheless the same as Go's and Rust's because they count **code lines** only (blank and comment lines are free) and because modern Java removed most of the boilerplate that once justified longer methods: records replace beans, switch expressions replace `if` ladders, `var` and lambdas shorten declarations. A Java method that needs more than 110 code lines of logic is as hard to verify as a Go function of the same length.

### Swing Builders
UI construction is long and flat: create a component, set properties, add it, wire an action. Its difficulty is not nesting but count, so constructors and `build*`/`create*`/`layout*` methods get the 160-line builder tier, provided their depth stays ≤ 3. Listener bodies are kept thin (they call named `Action`s) so that the logic lives in testable methods rather than in anonymous classes inside a layout method.

### Lambdas and Anonymous Classes
A lambda body is a closure that runs later, possibly on another thread; reading it requires a context switch, so it adds a nesting level. Methods of anonymous and local classes are separate units of behaviour and are measured on their own, as nested functions are in Julia.

### Flat Switch Exemption
A `switch` over a sealed hierarchy or enum with twenty arms that each delegate is the clearest possible dispatcher: the compiler checks exhaustiveness and the reader sees every case side by side. Counting each arm as a decision point would push agents toward visitor-pattern ceremony or maps of lambdas that hide the same branching. A switch therefore counts once; real decisions inside an arm count normally.

### Exhaustiveness Instead of `default`
On a sealed hierarchy, a `default` branch silently absorbs new subtypes. Without it, adding a subtype is a compile error at every switch that must handle it. This turns a whole class of "forgot to update the dispatcher" bugs into build failures, which is why `default` on sealed switches is banned (PMD `ExhaustiveSwitchHasDefault`).

---

## 4. Null, Optional and Untyped Libraries

Null is Java's equivalent of Rust's `unwrap`: every dereference is an unchecked claim. Agents handle it badly in both directions: they either sprinkle `if (x != null)` everywhere (nesting and noise) or assume non-null and crash on the first unusual input. The rule is a boundary discipline: inside `@NullMarked` code nothing is null; at the edge to untyped libraries (PDFBox returns `null` for every absent dictionary entry) an adapter converts absence into `Optional`, empty collections, or domain errors. The check happens once, where the knowledge is.

`Optional` is for return values only. As a field it adds an allocation and a third state (`null` Optional); as a parameter it forces callers to wrap and invites `Optional.get()` without a check. Both are common agent output, so the audit warns on them.

---

## 5. Exceptions: the Most Common Agent Failure in Java

Checked exceptions push agents toward the shortest way to make the compiler stop complaining: `catch (Exception e) {}` or `catch (Exception e) { e.printStackTrace(); }`. Each such block turns a diagnosable failure into silent wrong behaviour, often far from its cause; in a document checker that means a PDF reported as compliant because the check that would have failed threw and was swallowed.

The rules are therefore mechanical and enforced by three tools: no empty catch (java-audit, Checkstyle, PMD), no generic catch except at a boundary that says so (`// boundary:`), causes always preserved (PMD `PreserveStackTrace`). Boundaries exist (a task runner must survive a failing task; the EDT must not die), and naming them in a comment makes each one a reviewed decision rather than a reflex.

Try-with-resources is mandatory because manual `close()` in `finally` is routinely wrong (missed on one path, masking the original exception, or closing a resource that failed to open). For PDF libraries an unclosed document leaks file handles and scratch files.

---

## 6. Concurrency and the Event Dispatch Thread

Swing is single-threaded. The two classic failures are touching components from a background thread (rare, random corruption) and doing slow work on the EDT (a frozen window). Agents produce the second constantly: a button handler that parses a 300-page PDF inline works in a demo and freezes on real documents. The rule (all slow work in background tasks, results published with `invokeLater`) is simple to state and to review.

Virtual threads make blocking I/O cheap but pin their carrier thread inside `synchronized` blocks; private locks from `java.util.concurrent` avoid that and also prevent outside code from locking the same monitor.

---

## 7. Accessibility of the Tools Themselves

A desktop application is only as usable as its least accessible control. Accessible names, keyboard paths, and colour-independent state cost little when written with the component and a great deal when retrofitted, so they are part of the definition of "done" for every Swing component, not a later pass. Applications that check accessibility for others must meet this bar themselves.

---

## 8. Two-Tier Static Analysis

`java-audit` measures what the other tools cannot: tiered method sizes and depth that includes lambdas and switch expressions, with flat switches exempt. It uses the JDK's own parser, so it accepts exactly the language the compiler accepts and needs no extra installation. Checkstyle covers structural style that google-java-format leaves alone (nesting backstops, parameter counts, imports, naming); PMD covers semantic patterns (resource leaks, lost exceptions, exhaustive switches, cognitive-complexity backstops). Overlaps are deliberate where the cost of a miss is high (empty and generic catches).

Fast checks run on every commit. SpotBugs needs compiled classes and osv-scanner needs current advisory data, so they belong to the full gate run on every release. A missing analyzer is an error, never a silent skip: a gate that passes because its tools were absent is worse than no gate.

---

## 9. Dependency Hygiene

A Java application pulls in transitive dependencies it never names. Dependency locking makes the resolved set reviewable and reproducible; dependency verification detects a tampered or substituted artifact; osv-scanner reads the lockfile to report known vulnerabilities. Dynamic versions defeat all three and are banned.

---

## Temporary Files Live in One Tree per Project

A program that creates its temporary files directly in the system temporary directory leaves one entry per run there, and an interrupted run leaves it for good. Fixed names collide between parallel runs and between projects; predictable names in a shared, writable directory can be planted by another user. One private tree per user and project, `<tmpdir>/<user>/<project>/`, swept of entries older than 24 hours, bounds the garbage, keeps runs apart and refuses a planted directory. Java needs one extra step: it ignores `TMPDIR` and reads `java.io.tmpdir`, which defaults to `/tmp`, so a single helper builds the base and the test task points `java.io.tmpdir` into the tree. A cache is different: it exists to survive runs, so it lives in `$XDG_CACHE_HOME/<project>/` under the project's own invalidation policy. See the standards README, "Temporary and cached files".
