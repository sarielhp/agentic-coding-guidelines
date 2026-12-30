# Review of required and optional conventions

Decision record, October 23, 2026. The author approved flexible higher-level
writing guidance and required the low-level LaTeX conventions, especially
reindentation and prominent definition typography. Use `draw-figures` for
mathematical figure work. Explicit user and project instructions still apply.

**Requirement** means that the information or property must be present.
**Default** means to normally follow the recommendation, using judgment without
requesting permission for routine exceptions. **Project choice** means to select
a convention for the paper and apply it consistently. An option is not a reason
to change a working manuscript gratuitously.

| Convention discussed with the author | Treatment | Reason or exception |
|---|---|---|
| Exact algorithm input and output | Requirement for clarity; explicit restatement is a default | The reader must know the contract. A short procedure can inherit an unambiguous immediate context. |
| Repeat previously stated input/output | Default when it helps local reading | Repetition should prevent searching backward, not repeat obvious information mechanically. |
| Self-contained algorithm description | Requirement at the chosen abstraction level | Named subroutines and standard primitives can be referenced; their relevant contracts must be available. |
| Separate algorithm from analysis | Strong default | Make the procedure readable on its own. Distinguish assumptions for execution, correctness, and cost. |
| Choice of main result | Default | Lead with the strongest result that clarifies the idea. A technical refinement can go in a remark. |
| Self-contained theorem statements | Requirement (with environment factoring) | Every theorem, corollary, and cross-referenced lemma must make sense in isolation. Factor shared assumptions and problem definitions into their own labeled environments to keep statements concise, and allow consecutive local helper lemmas to inherit a subsection's standing setup while stating any changed hypotheses. |
| Statement and proof placement | Requirement (figure placement advisory) | Put the buildup before the statement. The proof follows immediately, without intervening prose or floats. Moving a figure out of a proof is advisory: move it earlier if it floats to a later page than its citation, ensuring caption and artwork notation is already defined. |
| Proof endings | Requirement | Every paper must use the solid-square QED symbol from `sariel.sty` (`\rule{2mm}{2mm}`) and check every QED symbol in the PDF, especially when a proof ends in a display. |
| Shared counter and section-scoped numbering | Requirement | All theorem-like environments (theorems, lemmas, corollaries, definitions, examples, problems, remarks, etc.) must share a single `[theorem]` counter numbered within sections, and figures, tables, and equations are numbered within sections (`\numberwithin{...}{section}`). |
| Standard `sariel.sty` preamble styling | Default | Unless a venue class controls headings or links, configure `T1`/`lmodern`, `mleftright`, muted `hyperref` `colorlinks` with automatic `pdftitle`/`pdfauthor`, and `titlesec` trailing periods on section numbers and run-in `\paragraph` headings (as in `templates/prefix.tex`). |
| Optional `sariel.sty` helper macros | Default (include only when used) | Use the canonical definitions in `templates/prefix.tex` / `sariel.sty` for extra environments, typed refs, `\TPDF`, math helpers (`\pth`, `\cardin`, `\Set`, `\eps`, `\IntRange`), compact lists, `\Term`, and complexity classes, including each in `prefix.tex` only if used or relevant for the paper. |
| Custom-text hyperlink variants (`*refY`) | Default (include only when used) | Use `\defrefY{label}{text}` (and matching variants `\lemrefY`, `\thmrefY`, `\correfY`, `\probrefY`, `\secrefY`, `\figrefY`, etc.) to link a term or phrase directly to its definition/statement without cluttering prose with explicit `(\defref{...})` parentheticals. |
| Correctness before running time | Default | Reverse the order if that makes dependencies clearer; combine simple analyses. |
| Four explicit headings for every algorithm | Optional; normally omit | Use headings only for a long, complicated description. |
| A few introductory sentences in each section | Default for substantive sections | A very short subsection may already explain its purpose in its first sentence. Avoid empty previews. |
| Subsection titles and prose | Default | Prefer short, informative titles and direct statements. Avoid rhetorical questions and filler such as “we have that.” |
| Word choice | Default | Use the simpler word when it conveys the same meaning. |
| Forbidden words | Requirement | Follow [Section 5](GUIDELINES.md#5-prose-and-illustrations). The convention checker reports forbidden words and suggests replacements. |
| Source layout | Strong default | Keep the entire paper in one main file and the macros in `prefix.tex`. Only books, class notes and similar works organized by chapter should split the text. Give each chapter its own directory. |
| Economy of notation | Default | Introduce a symbol when it makes the argument easier to follow. |
| Compact algorithm overview in Section 1 | Early overview is a default; exact placement is a project choice | The triangulation paper specifically requires Section 1. Other papers may need brief setup first. |
| Key concepts in definition environments | Default for central, reused concepts | Define local notation inline. Do not create a separate environment for every variable. |
| Sectioning commands inside proofs | Prohibited | Use ordinary paragraph breaks. Move material requiring headings before the theorem. |
| Present-tense exposition | Requirement | Use the present tense even when referring to later sections or proof steps. |
| Semicolons in prose | Avoid | A period usually gives the reader two shorter, clearer sentences. |
| Direct definitions | Preferred | The color of `\emphi` or `\emphw` already identifies the term. Omit redundant “we say (that),” “we call,” and “is called” phrasing. |
| A running example and figures | Recommended when they reduce abstraction | They are not mandatory for a short or already transparent argument. |
| Explain familiar constructions briefly | Default | Expand only the nonstandard detail needed for correctness or cost. |
| Shared prefix, typed references, BibLaTeX/Biber, separate figure files | Requirement under this standard | Follow the standard prefix (`templates/prefix.tex`); these mechanics are not optional writing preferences. Preserve explicit project instructions and mathematical content. |
| Layout normalization and reindentation with `tex-fmt` | Requirement | Run `tools/latex_fix_layout` to normalize delimiters and labels, then copy `tools/latex_indent` from the standards repository and use it directly on revised manuscript sources with the standard exclusions (`prefix.tex`, `figs/`). Copying `tex-fmt.toml` into the project repository is explicitly forbidden. Review the diff. A short edit is not a reason to skip formatting. |
| `\emphi{...}` when defining reused key concepts | Requirement of special importance | The author needs more visible definition typography than ordinary `\emph{...}`. Use it for defining occurrences, including inline definitions. |
| Label placement, reference helpers, and math-delimiter layout | Requirement | Apply the low-level conventions consistently and run `tools/latex_check_conventions`. |
| Figure production and integration | Apply `draw-figures` when creating or revising mathematical figures | Follow its artifact, reproducibility, label, caption-budget (standalone figures only; worked examples and required label definitions exempt), and inspection requirements. The decision to add a figure remains contextual. |
| Figure label size | Default | Match the surrounding body text approximately after scaling. |
| `\usepackage[in]{fullpage}` | Project choice | Required in the current triangulation drafts; do not override a venue's mandated layout. |
| `latexmk -norc`, build wrapper, and auxiliary location | Project choice | Follow the paper's recorded build command. This repository's temporary-file rules still apply. |
| General position | Mathematical scope, not a universal writing convention | State exactly what is assumed; do not introduce assumptions solely to make prose shorter. |
| Independent regression review after significant changes | Default | Compare the revised manuscript against the original in a fresh pass and fix degradations (altered scope, lost intuition, symbol/artwork mismatches, float drift). |

Precision and faithful claims remain requirements. Apart from the rules for
proofs, guidance on ordering, repetition, headings, and introductory prose
remains flexible. Low-level LaTeX requirements apply independently. For
example, a reused key term requires `\emphi` even in an inline definition.
Build commands and page layouts remain project-specific.

## December 30, 2026 — LaTeX skill comparison

The following decisions supplement the October record. The scope of the
requested work still governs which checks apply. A formatting request
alone does not call for a proof review or a new literature search.

| Topic | Treatment | Application |
|---|---|---|
| Claims and credit | Requirement | Attribute borrowed steps at the point of use. Compare guarantees under matching assumptions. Preserve useful verified locators. |
| Algorithm and proof details | Precision requirement | State the information needed to justify choices, recover the promised output and bound the entire run. Check parameter endpoints and any excluded cases. |
| Introduction and body | Writing default | Prefer a proof-free Introduction linked to precise results. The body should stand on its own. Keep formal statements immediately before their proofs. |
| Navigation | Paper defaults | Prefer a notation appendix above 40 pages and omit contents below 80. Use the distinct page counts in [Section 3](GUIDELINES.md#3-organize-for-a-reader-who-has-not-followed-the-research). Link from the contents only if present. |
| Named citations | Requirement | Give one surname, both surnames in order, or the first surname and `\etal` for three or more authors. Avoid duplicate names from citation commands. |
| Notation and tables | Defaults | Prefer `\Set` with a vertical bar and consistent notation helpers. Keep comparison tables legible, with captions below and decisive qualifications visible. |
| Figure descriptions | Requirement for informative figures in scope | Supply text alternatives, integrate them when preparing the document and check the distributed formats. Only visible descriptions count toward the existing prose budget. |
| Review coverage | Scope dependent | Recheck affected claims, references and output. Inspect all tables for a whole-paper cleanup. Check document structure when producing tagged PDFs. |
