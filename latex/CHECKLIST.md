# Completion checklist

Use for a paper revision; it is not a substitute for mathematical review. Record
each applicable item as done or incomplete. Mark an item not applicable only
when it is outside the change's scope, with a brief reason when not obvious.
Report unavailable tools or blocked checks as incomplete, not as passes.

- [ ] **Algorithm exposition:** affected procedures have clear inputs, outputs,
  steps, correctness arguments, and resource bounds at the intended level of
  detail. Referenced structures are available when used. The procedure can
  be followed independently of its analysis. The assumptions needed for
  execution, correctness, and resource bounds are clear.
- [ ] **Algorithm details.** Trace a branch at equality and a complete
  return path. Account for recovering a promised witness, changes in input
  size, conditioning, retries and the cost or failure bound for the full run.
- [ ] **Claims and credit.** Credit borrowed steps where used. Check novelty,
  improvement and tightness claims against the relevant sources under the
  same assumptions. Verify the named authors, citation keys and locators.
  Record uncertain priority or unavailable evidence.
- [ ] **Bounds.** Check hidden dependencies, endpoints, small cases and
  recursive subproblems. Verify that simplified logarithms preserve the
  promised bound. Compare summaries with the exact result.
- [ ] **Choice of results:** the main statement brings out the strongest
  illuminating result. Consider a remark for a more technical refinement.
- [ ] **Theorem statements:** read every theorem, corollary, and
  cross-referenced lemma in isolation and check its inputs, assumptions,
  notation, parameter ranges, and guarantee. Factor shared assumptions and
  problem definitions into their own labeled environments so statements stay
  concise; consecutive local helper lemmas may inherit a subsection's
  standing setup while stating any changed hypothesis explicitly.
- [ ] **Organization and prose:** subsection titles are short and informative.
  Use the simpler word when it conveys the same meaning. Resolve every
  forbidden word reported by `latex_check_conventions`.
  Replace empty openings, rhetorical questions, and filler such as “we have
  that” with direct statements.
- [ ] **Reading order.** Read the abstract on its own and the body without
  the introduction. Follow previews to results. Check that each instruction
  identifies the affected objects, scope, result and purpose when needed.
- [ ] **Navigation.** Check the two page counts in Section 3 after layout.
  For a notation appendix, check coverage, scopes and each definition link.
- [ ] **Source layout.** Keep the whole paper in one main file and its
  macros in `prefix.tex`. These should be the only two `.tex` files.
  Only books, class notes and similar chapter-based works should split
  the text, with a separate directory for each chapter.
- [ ] **Required source formatting:** the normalization (`tools/latex_fix_layout`)
  and `tex-fmt` workflow ran using `tools/latex_indent` (copied directly from standards;
  copying `tex-fmt.toml` is explicitly forbidden) with its prescribed exclusions. The
  diff was inspected for unintended mathematical or typographic changes.
- [ ] **References and conventions:** the convention checker (`tools/latex_check_conventions`)
  ran; citations, typed references, label targets, and relevant diagnostics were checked.
  `prefix.tex` follows `templates/prefix.tex` (`T1`/`lmodern`, `mleftright`,
  `hyperref` muted `colorlinks` and PDF metadata, `titlesec` heading periods
  where venue class permits) and includes optional `sariel.sty` macros and
  packages (including `*refY` helpers such as `\defrefY` for uncluttered
  term-to-definition links) only when used or relevant for the paper.
- [ ] **Proof structure and numbering:** each proof immediately follows its
  statement in the source and PDF. No proof contains a sectioning command,
  including `\paragraph`, `\subparagraph`, or any starred form. Every proof
  must end with the visible solid-square QED symbol from `sariel.sty`
  (`\rule{2mm}{2mm}`) in the PDF, including proofs ending in a display. All
  theorem-like environments (theorems, lemmas, corollaries, definitions,
  examples, problems, remarks, etc.) share one counter numbered within
  sections (`[theorem]`), and figures, tables, and equations are numbered
  within sections (`\numberwithin{...}{section}`).
- [ ] **Present tense:** the exposition uses the present tense throughout,
  including previews and proof steps. Check for “we will” and “we’ll.”
- [ ] **Sentence length:** review semicolons in prose and use a period
  where two shorter sentences read more clearly.
- [ ] **Direct definitions:** where `\emphi` or `\emphw` highlights a term,
  remove redundant “we say (that),” “we call,” and “is called” wording.
- [ ] **Mathematical notation:** remove symbols and indices that do not
  simplify the argument. The paper avoids `A` and `a`, including indexed
  forms. The only exception is `\mathcal{A}` to denote an arrangement. When
  renaming symbols, verify that replacements do not collide with or visually
  crowd nearby notation.
  Check shorthand, macro expansions and units across text, tables and figures.
  Inspect set-builder separators by hand.
- [ ] **Definition visibility:** defining occurrences of reused key concepts
  were read for meaning and checked for the `sariel.sty` version of `\emphi`,
  including its color, bold italics, and index hook. Compiled font/color data
  were checked where available, and representative occurrences in each affected
  style or layout, plus flagged or uncertain ones, were visually inspected.
  Ordinary emphasis and later mentions have not been indiscriminately converted.
  Neither source checks alone nor PDF metadata alone establish visual clarity.
- [ ] **Build and targeted PDF checks:** the paper builds using its recorded
  workflow; relevant diagnostics and available text/layout checks were assessed.
  Changed figures, flagged regions, and representative affected layouts were
  visually inspected at a readable size under Section 8 of `GUIDELINES.md`.
  Full-page images were used where page context mattered; a whole-paper image
  pass was not required merely because prose or pagination changed.
- [ ] **Tables.** Compare entries with their stated results. Verify headings,
  units, qualifications, captions and links at print size. Include every
  table in a whole-paper cleanup.
- [ ] **Accessibility.** Check informative figures' text alternatives in each
  delivered format, including reused views. For tagged PDFs, inspect reading
  order, heading hierarchy, formula structure and table headers. Record gaps.
- [ ] **Figures, when changed:** generators ran; matching nonempty PDF/Ipe files
  and editable sources are present; every new or modified figure page was
  inspected. After scaling, label size approximately matches the body text.
  Check placement near the citing passage (move a float earlier if it lands on
  a later page), references, required label definitions, and the combined
  caption/prose budget for standalone figures (worked examples are exempt; any
  other budget exception has the required source comment).
- [ ] **Conflicts:** any real venue or project conflict has a narrow documented
  resolution. Unaffected requirements remain in force.
- [ ] **Independent regression review (for significant changes):** after
  substantive rewrites, an independent review compared the revised manuscript
  against the original and fixed any degradations (altered scope or dropped
  hypotheses, lost intuition, orphaned or premature symbols in prose,
  captions, or figure artwork, and float drift).
- [ ] **Mathematical review, when in scope.** Check quantifiers, symmetry,
  degeneracies, both directions of equivalences and the final inference.
  Recompute examples and trace changed conclusions through later uses.
- [ ] **Completion report:** distinguish document production, mathematical review,
  and experiments. Record automated checks, actual visual coverage, and outstanding
  concerns. Do not present sampled visual checks as a complete visual pass or
  claim a proof was verified by a successful build.

Exact commands, tool configurations, and production steps are provided by the
repository tools ([`tools/latex_fix_layout`](tools/latex_fix_layout), [`tools/latex_indent`](tools/latex_indent),
[`tools/latex_check_conventions`](tools/latex_check_conventions)) and the project's build instructions.
Do not maintain a competing workflow here.
