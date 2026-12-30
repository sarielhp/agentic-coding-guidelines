# Guidelines for mathematical papers and LaTeX

Classification approved by the author, October 23, 2026. See
[CONVENTIONS-REVIEW.md](CONVENTIONS-REVIEW.md) for the decisions. Precision and
low-level LaTeX mechanics are requirements; higher-level exposition rules are
defaults. Explicit user and project instructions take precedence.

## 1. Precision and honest scope

- Make each claimed result, its assumptions, and the meaning of its parameters
  identifiable. Define mathematical objects before using them substantively.
- Preserve distinctions that matter to the argument: geometry versus stored
  representation, preprocessing versus queries, existence versus construction,
  and an example versus a proof.
- Give enough information to justify the claimed result and resource bounds.
  Identify external theorems and the hypotheses needed to apply them.
- Report proof review, experiments, and document-production checks separately.
  A successful build or finite experiment does not certify a general theorem.
- Formatting and editorial changes must preserve mathematical meaning. If a
  purported clarification changes an assumption or guarantee, identify it as a
  mathematical change and check the affected uses.

## 2. Describe algorithms at a useful abstraction level

Prefer the following progression. These are parts of the exposition, not four
mandatory headings. Use headings only for long, complicated descriptions.

1. **Input and output.** State the objects received and the result returned.
   Include representations, preprocessing, supported operations, and failure
   behavior when they affect use or cost. Repeat earlier information when that
   saves the reader a search. Omit an explicit statement only when the immediate
   context makes it entirely clear.
2. **Algorithm.** Describe what happens without interleaving the cost analysis
   or proof. Specify the decisions and state changes needed to determine the
   procedure. For recursion, make the smaller instances and stopping condition
   clear. For a loop, describe an arbitrary iteration, not only an example run.
3. **Correctness.** Explain why the procedure terminates and meets its contract.
   Use the invariant, induction, or structural fact appropriate to the algorithm.
4. **Running time.** Define the size measure and account for relevant operations,
   preprocessing, recursive calls, and storage. Distinguish worst-case,
   amortized, and expected bounds when applicable.

Keep the algorithm separate from its analysis. A reader should be able to
implement the procedure without extracting steps from a proof. Brief comments
or forward references can explain a step or parameter choice, and separating
a procedure from its proof must not discard the high-level intuition for why
the design works (keep that intuition right before the algorithm or at the
start of the proof). Correctness and running time may appear in either order
or together for a simple procedure.

Distinguish the assumptions needed to run the algorithm, prove correctness,
and bound its cost. For example, a search may use only distance comparisons
and work in every metric space. If low dimension enters only in a packing
argument that bounds the running time, say so explicitly.

Use structured prose, lists, or pseudocode according to the procedure. Familiar
operations such as sorting, tree traversal, and balanced recursive partitioning
usually need only a short description. State any nonstandard convention that
affects the proof. Self-contained exposition does not require reimplementing
every standard primitive.

For hierarchical data structures, say what is already constructed at each call.
In particular, distinguish building a parent using completed children from
querying a completed parent. Avoid informal references to an oracle whose
construction depends on the operation currently being explained.

## 3. Organize for a reader who has not followed the research

- Give the problem, main result, and algorithm's broad structure early. For a
  long construction, provide a compact overview with references to its stages.
- Open substantive sections with the result, the obstacle, or the key idea.
  An opening such as “In this section we describe our algorithm” adds nothing
  to the heading. A short subsection can start directly with the argument.
- Prefer short, informative subsection titles. Name the construction, result,
  or proof step that a reader might want to find again.
- Lead with the strongest result that makes the main idea clear. If a sharper
  bound adds bookkeeping without a new insight, consider giving the refinement
  in a remark. Include enough justification to support the sharper claim.
- State the final argument directly. Keep superseded variants and research
  chronology in development notes unless needed to explain a current choice.
- Put the geometric or combinatorial mechanism before lengthy bookkeeping
  when possible. To preview a later theorem, summarize its conclusion and
  refer to the formal statement and proof.
- Use an example when it exposes a difficult distinction. Reuse it when helpful,
  and ensure it exercises the feature being explained. Its role is explanatory;
  it does not replace a general argument.

## 4. Definitions, notation, and proofs

- Prefer definition environments for central concepts used repeatedly. Define
  short-lived notation inline. Put a brief interpretation near a formal
  definition if the interpretation makes it easier to use.
- **Required definition typography:** mark a key term being defined and used
  later with `\emphi{...}`, whether the definition is inline or in an environment.
  Ordinary `\emph{...}` and black bold italics do not implement the author's
  convention. Use the colored, indexing definition from
  `/home/sariel/papers/styles/sariel.sty`, reproduced below. Load that style or
  copy the three definitions into `prefix.tex` with `xcolor`; do not substitute
  the separate `\emphw` macro. Preserve the `\index` hook; producing a printed
  index is a separate manuscript choice. Use `\emph` for ordinary emphasis.
  Do not mark every later use of a defined term.

  ```tex
  \usepackage{xcolor}
  \definecolor{blue25emph}{rgb}{0, 0, 11}
  \newcommand{\emphic}[2]{\textcolor{blue25emph}{\textbf{\emph{#1}}}\index{#2}}
  \newcommand{\emphi}[1]{\emphic{#1}{#1}}
  ```

  These are the literal color and macro definitions in `sariel.sty`. When
  synchronizing them, consult that file rather than choosing a substitute color.
- Prefer direct definitions. When `\emphi` or `\emphw` highlights a term,
  the color already identifies what is being defined. Omit redundant
  introductory wording such as “we say (that),” “we call,” or “is called”
  when it adds no information. For example, write “A vertex is
  `\emphi{isolated}` if it has degree zero.”
- Introduce notation only when it makes the argument easier to follow.
  For a quantity used once or twice, prefer words if they are equally concise.
  Avoid unnecessary indices. Use consistent names for distinct objects and
  explain when multiple records can represent the same geometric point.
- Avoid both uppercase `A` and lowercase `a` as mathematical notation, including
  indexed forms such as `A_i` and `a_i`. The only exception is `\mathcal{A}`
  to denote an arrangement. When renaming notation (for this rule or any other
  cleanup), choose fresh symbols that do not collide with—or visually
  crowd—other symbols used locally (for example, avoid introducing `T` right
  next to a local coordinate `t`, or overloading one letter such as `S` across
  several nearby roles).
- **Every theorem must be self-contained.** Read every theorem, corollary,
  and cross-referenced lemma in isolation. It must identify the input,
  assumptions, parameters and their ranges, and the precise guarantee, and
  define the symbols needed to interpret it. To keep statements both
  self-contained and concise, place recurring assumptions, standing setups,
  and problem definitions in their own labeled environments (such as
  `problem`, `assumption`, or `definition`) and cite them alongside
  established terminology and previously defined algorithms—preferring
  custom-text hyperlinks such as `\defrefY{<label>}{<term>}` (see Section 6)
  when linking a term back to its definition would otherwise clutter the
  statement with repeated parentheticals like `(\defref{...})`. Consecutive
  local helper lemmas within a subsection may inherit the subsection's
  standing setup instead of repeating boilerplate, provided every hypothesis
  that changes or narrows the scope is stated explicitly.
- **Place each theorem immediately before its proof.** Put motivation,
  constructions, and supporting lemmas before the statement. Apply the same
  rule to other statements proved in the paper. No prose, figure, or table
  should intervene between a statement and the start of its proof.
- **Keep figures near their citations.** Moving a figure out of a proof is
  advisory rather than mandatory. If a figure lands on a later page than the
  proof or passage that cites it, try moving it earlier in the source so it
  appears close to its citation, checking that its caption and artwork labels
  use only already defined or self-contained notation.
- Never use a sectioning command inside a proof. This includes `\part`,
  `\chapter`, `\section`, `\subsection`, `\subsubsection`, `\paragraph`,
  `\subparagraph`, and their starred forms. Use ordinary paragraph breaks.
- **Required QED symbol:** every paper must use the solid square QED symbol
  from `/home/sariel/papers/styles/sariel.sty` (load that style or copy the
  definitions into `prefix.tex` when using `amsthm`; do not keep the default
  hollow square):

  ```tex
  \newcommand{\myqedsymbol}{\rule{2mm}{2mm}}
  \renewcommand{\qedsymbol}{\myqedsymbol}
  ```
- **Shared counter and section-scoped numbering:** all theorem-like
  environments (`theorem`, `lemma`, `corollary`, `proposition`, `claim`,
  `fact`, `observation`, `definition`/`defn`, `problem`, `example`, `remark`,
  `assumption`, etc.) must share a single counter numbered within sections
  (`\newtheorem{theorem}{Theorem}[section]` and `[theorem]` for every other
  environment). Never give `example`, `definition`, `remark`, or similar
  environments an independent counter. Number figures, tables, and equations
  within sections as well:

  ```tex
  \numberwithin{figure}{section}
  \numberwithin{table}{section}
  \numberwithin{equation}{section}
  ```
- Explain the decisive step in a difficult proof. Do not replace it by a claim
  that the conclusion is clear. Give long proofs a short route through their
  main steps; let short proofs remain short.
- Prefer the most direct readable argument. Do not mandate a proof style or
  introduce cases merely to fit a template.
- Use words to connect formulas and identify what an inequality or recurrence
  is counting. Long calculations should have an intelligible prose argument.

## 5. Prose and illustrations

Use the simpler word whenever it conveys the same meaning. Keep a
technical term when replacing it would lose precision.

**Forbidden words.** “Abscissa” must not be used in manuscript prose,
including headings, captions and tables. Write “$x$-coordinate” instead.
Replace both “abscissae” and “abscissas” with “$x$-coordinates.”
For a bound, “The centers differ horizontally by at most one” often
reads more naturally. The
[convention checker](tools/latex_check_conventions) reports each use
with its file, line number and suggested replacement.

Write the paper in the present tense, including previews of later sections
and steps of a proof. Avoid future-tense promises such as “we will show.”
Write “We show” or “Section 4 proves the bound.”

Avoid rhetorical questions. State the point directly. For example,
“Enlarging the queue alone is insufficient” tells the reader what the
example establishes.

Avoid semicolons in prose. A semicolon usually signals a good place to
end the sentence. Prefer a period and two shorter, clearer sentences.

> “Do not use semicolons. … All they do is show you’ve been to college.”
>
> — Kurt Vonnegut, [*A Man Without a Country*, chapter 3](https://languagelog.ldc.upenn.edu/myl/VonnegutLessonInCreativeWriting.pdf#page=1)

Avoid filler phrasing such as “we have that.” Following Knuth, Larrabee, and
Roberts (*Mathematical Writing*), write “We have $x = y$” (or state the
relation directly) rather than “We have that $x = y$.”

Use concrete verbs, clear antecedents, and consistent terminology. Read important
passages for flow. Avoid unexplained jargon, long noun clusters, and references
such as "the above argument" when several arguments could be meant. Do not
enforce a sentence-length quota or automatically replace grammatical phrases.

Use each figure to convey a specific point, such as why two cases differ.
Labels and orientations should match the text. Captions should say what the
reader should notice. After scaling, figure labels should be approximately
the same size as the surrounding body text. Check the figure in the compiled
paper as specified in Section 8.
Retain editable sources, and do not rely on color alone to distinguish essential
objects.

## 6. Required LaTeX mechanics

Apply the low-level conventions and tooling of this standard (see
[standard tooling and workflows](README.md#standard-tooling-and-workflows)). These are requirements,
not discretionary exposition advice. Preserve metadata, citation targets, and
label identities. Follow explicit project build and page-layout instructions.

- **Keep a paper in one main file.** The paper directory should contain
  exactly two LaTeX sources, the main file and [`prefix.tex`](templates/prefix.tex).
  Put imports, macros, theorem definitions and reference helpers in
  `prefix.tex`. Load it with `\input{prefix}` from the main file. Keep the
  class, bibliography resources, metadata and the entire text there,
  including all sections, proofs and appendices. Even for a long paper,
  avoid putting sections in separate files or subdirectories.
- **The only exception is a work organized by chapter**, such as a book
  or class notes. Keep one main file and a shared `prefix.tex` at the
  root. Give each chapter its own directory. For example, the main file
  can load `\include{intro/chapter}` and `\include{graphs/chapter}`.
  The [convention checker](tools/latex_check_conventions) reports layout
  warnings separately from errors.
- **Standard preamble defaults from `sariel.sty`:** unless a venue class
  controls the relevant styling, configure `prefix.tex` with `T1`/`lmodern`
  (under pdfLaTeX) or `fontspec`, `mleftright`, `hyperref` with `breaklinks`,
  `colorlinks=true`, muted link/cite/URL colors, and automatic
  `pdftitle`/`pdfauthor` metadata, section-scoped numbering for figures,
  tables, and equations, and `titlesec` trailing periods on section numbers
  and run-in `\paragraph` headings (as in `templates/prefix.tex`).
- **Include optional `sariel.sty` commands only when used or relevant:** keep
  each paper's `prefix.tex` lean—do not copy unused macros or packages. When
  a paper needs any of the following, copy the canonical definition from
  `templates/prefix.tex` (or `/home/sariel/papers/styles/sariel.sty`):
  additional theorem environments (all sharing `[theorem]`), additional typed
  reference helpers (`\exmlab`/`\exmref`, `\remlab`/`\remref`,
  `\problab`/`\probref`, `\proplab`/`\propref`, `\clmlab`/`\clmref`,
  `\obslab`/`\obsref`, `\tablab`/`\tabref`, `\apndlab`/`\apndref`,
  `\alglab`/`\algref`, `\asmlab`/`\asmref`, `\itemlab`/`\itemref`), `\TPDF`
  for math inside section headings, common math helpers (`\pth`, `\cardin`,
  `\Set`, `\eps`, `\IntRange` with `stmaryrd`), `enumitem` compact list
  environments (`compactenumA`/`a`/`i`, `compactitem`), and `\Term` or
  complexity-class macros (`\NP`, `\NPHard`, `\NPComplete`, `\coNP`,
  `\POLYT`).
- Use BibLaTeX with Biber, `\addbibresource`, and `\printbibliography`.
  Do not mix in BibTeX commands. Check bibliographic facts against
  sources rather than trusting inherited entries.
- Use typed labels and references, such as `\lemlab`/`\lemref`,
  `\seclab`/`\secref`, `\figlab`/`\figref`, and `\eqlab`/`\Eqref`. Define raw
  primitives only in the helpers. Load `\usepackage{caption}` (before
  `hyperref`) so figure and table hyperlinks jump to the top of the float
  rather than its caption.
- **Uncluttered definition links (`*refY`):** when linking a term or phrase
  back to its definition or statement without printing an explicit reference
  such as `(\defref{...})`, use `\defrefY{<label>}{<text>}` and its matching
  variants (`\lemrefY`, `\thmrefY`, `\correfY`, `\probrefY`, `\secrefY`,
  `\figrefY`, `\exmrefY`, `\remrefY`) from `sariel.sty` (for example,
  `\defrefY{foo}{valid}` instead of `valid (\defref{foo})`). Keep ordinary
  `\defref`/`\lemref`/`\thmref` when the prose refers directly to the
  numbered statement (e.g., “by `\lemref{rows}`”). Define in `prefix.tex`
  only the `*refY` variants actually used in the paper.
- Put a typed label on its own line. In a labeled environment, put it first,
  followed by a line containing only `%`, with the label line ending in `%`.
  The exception is captioned floats (`figure`, `figure*`, `table`, `table*`),
  where the standard `\caption{...}` sets the float number and `\figlab{...}`
  (or `\tablab{...}`) goes immediately after `\caption{...}` on its own line.
- Use `\emphi{...}` for a term being defined and reused, as required in Section 4;
  use ordinary emphasis for ordinary emphasis. If naming a work with three or
  more authors in prose, use `FirstAuthor \etal \cite{key}`.
- Use `\[ ... \]` for unnumbered displays and an appropriate numbered
  environment for numbered equations. Put math delimiters on separate source
  lines (as formatted by `tools/latex_fix_layout`). `\begin{math} ... \end{math}` is inline
  math, even when its source spans lines; never use a formatting pass to change
  an inline formula into a display or vice versa unintentionally. Preserve short
  inline `$...$`; replace `$$...$$` with display delimiters.
- Put figure assets under `figs/`, retain editable sources, and include separate
  PDFs for vector figures. Preserve existing editable TikZ sources. For
  mathematical figure work under `draw-figures`, follow Section 7.
- **Normalization and `tex-fmt` reindentation are required even for short edits.**
  Review the source diff and preserve mathematical meaning. Run `tools/latex_fix_layout`
  to normalize delimiters and labels, then run `tools/latex_indent`. Projects must copy
  `tools/latex_indent` from this standard into the repository (e.g. at `tools/latex_indent`)
  and use it directly. Copying `tex-fmt.toml` into project repositories is explicitly
  forbidden; `tools/latex_indent` encapsulates and resolves the standard configuration
  directly. Apply the tool's default exclusions (`prefix.tex`, `figs/`, generated files);
  command sequences belong in the tools, not in a second copy here.
- Run the convention checks (`tools/latex_check_conventions`) and the project's build. Fix broken citations and
  references, inspect significant layout warnings, and perform the targeted PDF
  checks in Section 8.
  If a tool is unavailable, report the unfinished check; hand formatting does
  not count as running it. Follow the completion checklist below.

Routine formatting does not authorize rewriting mathematical claims or a broad
grammar pass. Follow the convention checks (`tools/latex_check_conventions`).
Preserve meaning when repairing long displayed equations.

## 7. Mathematical figure workflow

Use `draw-figures` when creating or revising mathematical figures. Its full
instructions govern the work, including its stated preferences and exceptions.
Keep API calls, regeneration commands, and detailed production steps in the
skill and each figure's generator. The stable requirements are:

- Use Julia with QuickEnv, BasicCompGeometry's Ipe backend, and mathematical
  LaTeX labels. Follow the skill's reference material and verify APIs before use.
- Deliver matching vector PDF and editable Ipe files from the same backend,
  together with the reproducible Julia source. Follow the existing layout or use
  `figs/<name>.pdf`, `figs/<name>.ipe`, and `julia/<name>.jl`. Keep regeneration
  reproducible and independent of the caller's directory. Preserve manual
  Ipe edits. A PDF alone, or a raster image embedded in Ipe, is incomplete.
- Use actual mathematical labels and a self-contained figure macro preamble.
  Follow the skill's palette, contrast, arrowhead-clearance, and label conventions;
  inspect geometry and typography at the final inclusion size.
- For standalone figures, keep captions, subcaptions, and figure-specific
  explanatory prose within six combined typeset lines, aiming below four.
  Count rendered lines, not source newlines. Worked examples tied to a figure
  are exempt from this prose budget, and never cut a notation definition
  needed to read the figure's own labels to fit the cap. Other longer
  necessary explanations require the nearby source comment specified by the
  skill; this is a documented exception, not an automatic permission request.
  Do not evade the budget by moving text into the artwork.
- Verify both nonempty artifacts, editable geometry, labels, and every new or
  modified figure page. When integrating, check the manuscript's references,
  final figure size, and combined prose budget. Report unverified results
  accurately and keep scratch files outside the figure directory.

The choice to include a figure remains a writing judgment. These instructions
apply to figure work; they do not authorize adding figures during a discussion
or a request for suggestions only.

## 8. Final reading and efficient PDF checks

Check that each algorithm's contract, procedure, correctness, and resource bound
can be found without assembling fragments from several proofs. Check symbol
definitions and the availability of every invoked structure. Follow overview
references to ensure they lead to the promised details. Inspect examples against
the stated assumptions. Review prose and mathematics from the LaTeX source or
appropriate extracted text; preserve mathematical notation when extracting it.
Full textual coverage does not require full visual coverage. Do not routinely
convert the whole paper to images or send every page to a vision model for a
prose revision.

**Screen the compiled document, then inspect selected regions.** Use compiler
diagnostics, reference checks, and available structured PDF information to locate
problems. Text positions, fonts, sizes, and colors can be inspected directly with
tools such as `mutool`; text extraction can also check reading order and caption
placement. Return compact findings to the reviewing agent rather than dumping
the entire PDF's metadata into its context. Suspicious bounds, spacing, or overlap
reports are candidates for inspection, not reliable verdicts on layout.

Select visual checks according to the change and the diagnostic results:

- Check that no float separates a statement from its proof in the PDF.
  Verify that every proof ends with the visible solid-square QED symbol
  (`\rule{2mm}{2mm}` from `sariel.sty`), including proofs ending in displayed
  equations. If the symbol falls on a line by itself, use `\qedhere` where the
  proof environment supports it.
- Inspect each new or modified figure, including its labels and caption at the
  final inclusion size. The figure-specific requirements in Section 7 remain.
- Inspect regions implicated by unresolved diagnostics or ambiguous extraction,
  and changed dense equations, tables, or pseudocode when their layout needs
  visual judgment. Include enough surrounding text to assess the concern.
- Inspect representative definition styles and affected page layouts. Broaden
  the selection when fonts, macros, page geometry, or float settings change,
  or when a sample reveals a recurring problem. A full visual pass is appropriate
  when explicitly requested or when a concrete concern requires that coverage.
- Render the needed PDF region directly when it suffices; use a full page when
  page composition or reading order is at issue. Retain readable resolution.
  Reuse inspections and renderings of unchanged content under unchanged layout
  and rendering settings. Page numbers alone do not establish that a region is
  unchanged after text has reflowed.

**Audit definitions semantically and visually.** Read the defining occurrences
of key concepts, including inline definitions, and check that the source uses
the required `\emphi` implementation. A formatter cannot decide which concepts
are central or whether their definitions make sense. Check the compiled font and
color information where available, and visually inspect representative defining
occurrences in each affected style or layout, plus any flagged or uncertain ones.
This retains a manual legibility check without requiring an image of every
definition or every changed page. Source markup alone does not establish the
compiled appearance; metadata alone does not establish visual clarity.

**Run an independent regression review after significant changes.** When
applying these standards produces substantial rewrites (such as hoisting
algorithms out of proofs, tightening theorem statements, or renaming
notation), run an independent review (e.g., a fresh reviewer or separate
pass) comparing the revised manuscript against the original, and fix any
degradations it finds. Pay particular attention to altered scope or dropped
hypotheses, deleted intuition or motivation, orphaned or out-of-order
symbols in prose, captions, or figure artwork, and floats drifting far from
their citations or across section boundaries.

Record the automated checks and the pages or regions visually inspected. State
coverage and unresolved concerns accurately; do not report sampled inspection
as inspection of every page. Missing extraction capabilities may require broader
visual checks, but do not automatically require a whole-paper image pass.

Use [CHECKLIST.md](CHECKLIST.md) to record completion. Unavailable checks remain
incomplete; checks outside the change's scope can be marked not applicable.

Treat automated diagnostics as specific observations, not verdicts on writing
quality or mathematical truth. Record material exceptions or incomplete checks
without turning ordinary editorial decisions into approval requests.

## 9. Resolve genuine convention conflicts narrowly

First distinguish a real constraint from an existing habit. A required venue
class or bibliography system can conflict with this standard; an old manuscript
using a different style is not by itself an exception to an authorized conversion.

Look for a compatible implementation that satisfies both requirements. If the
venue mandates BibTeX, for example, its bibliography workflow may need a specific
exception while typed references, reindentation, and prominent definitions remain
in force. Record the actual constraint, the affected convention, and the chosen
adaptation in the project's instructions or build notes. Keep the exception as
narrow as possible and identify any checks it makes inapplicable.

Do not silently weaken a reader-facing requirement such as definition visibility
to accommodate a template. Follow explicit user decisions already given; ask for
a choice only when a material conflict remains unresolved. Routine editorial
choices under the writing defaults do not require approval.
