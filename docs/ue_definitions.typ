// Definitions of underemployment in the Underemployment package.

#let accent = rgb("#1f4e79")
#let warnFill = rgb("#fff4e5")
#let warnStroke = rgb("#e69500")
#let headFill = rgb("#e8eef5")
#let noteSize = 9pt

#set document(title: "Underemployment Definitions")
#set page(paper: "us-letter", margin: 1in, numbering: "1")
#set text(size: 11pt)
#set par(justify: false)
#set heading(numbering: "1.")
#show heading: set text(fill: accent)
#show raw: set text(size: 0.95em)

#let warnbox(body) = block(
  fill: warnFill, stroke: (left: 3pt + warnStroke),
  inset: 10pt, radius: 2pt, width: 100%,
)[#body]

#let srcnote(body) = text(size: noteSize, fill: luma(90))[Code: #body]

#align(center, text(size: 17pt, weight: "bold", fill: accent)[Underemployment Definitions])
#align(center, text(size: noteSize)[Underemployment package. Written 2026-10-05. Updated 2026-10-21.])

= Overview

The package uses *one concept* of underemployment (UE): a BA holder working in a non-graduate occupation.

Cases differ only in how *graduate occupations* are defined.

#table(
  columns: (auto, auto, 1fr, auto),
  inset: 6pt,
  fill: (_, y) => if y == 0 { headFill },
  table.header([*Settings*], [*Data*], [*Graduate occupation if*], [*Cutoff*]),
  [`:default`, `:men`, `:test`], [CPS], [share of jobs requiring BA (BLS) above cutoff], [0.2],
  [`:gradOccsFracBA`], [CPS], [share of workers with BA (CPS, latest year group) above cutoff], [0.5],
  [`:nscg`], [NSCG], [hand classification of occupation codes; or self-reported BA requirement], [—],
)

= Common Structure (CPS)

- *Graduate:* CPS `educ >= 110`, i.e., BA or more. MA and PhD holders count as graduates.
- *Four-way classification* (variable `GradsGradOccs`):

#align(center, table(
  columns: (auto, auto, auto),
  inset: 6pt,
  align: center,
  fill: (x, y) => if y == 0 or x == 0 { headFill },
  [], [*Graduate occ.*], [*Non-graduate occ.*],
  [*Graduate*], [Graduate], [*Underemployed*],
  [*Non-graduate*], [Overemployed], [Non-graduate],
))

- Workers whose occupation cannot be classified are dropped. A code comment says this removes about 12% of the sample.

#srcnote[`has_ba` in `derived_vars.jl`; `add_grad_occs!` and `grad_gradocc_match` in `prepare_data.jl`.]

= Case 1: BLS Share of Jobs Requiring a BA

Settings `:default` (also `:men`, `:test`). Definition object `GradOccRequBA(0.2)`.

- For each occupation, compute the *share of jobs that require a BA or more*.
  - Source: BLS `2023-complete-dataset.xlsx`. Share of jobs by required education level, by SOC 2018 code.
  - Share = 1 − cumulative share requiring an associate degree or less.
  - Each Census occupation maps into several SOC codes. Take the unweighted mean across them.
  - Some occupations are set by hand (`set_ed_requ_by_hand!`).
- *Graduate occupation:* share $> 0.2$. Share $<= 0.2$ is non-graduate.

#srcnote[`add_baRequOccs!` in `prepare_data.jl`; `edRequirements_one_cpsOcc` and `prepare_occ_data` in `occup_crosswalk.jl`; `bls_data.jl`.]

= Case 1b: Requirements-Based UE Rate (no cutoff)

Settings `:default`. Produced alongside Case 1 by `show_ue_by_requirements`. Output: `fracUnderRequ_Y.pdf`, `fracUnderRequ_shortOccs_Yg.txt`.

This series does not classify occupations as graduate or not. It uses the share of jobs requiring a BA directly.

- For occupation $j$ in year $t$, let $N_(j t)$ be employment and $B_(j t)$ the number of BA workers (CPS weights). Let $r_j$ be the share of jobs requiring a BA (BLS, as in Case 1; constant over time).
- *Assumption: no overemployment.* All $r_j N_(j t)$ jobs that require a BA are held by BA workers.
- Then the remaining BA workers are underemployed: $U_(j t) = B_(j t) - r_j N_(j t)$.
- UE rate in year $t$: $sum_j U_(j t) \/ sum_j B_(j t)$.

#warnbox[
  *Assumption can fail.* If $B_(j t) < r_j N_(j t)$ (`baRatio` $= B_(j t) \/ (r_j N_(j t)) < 1$), there are fewer BA workers than jobs requiring a BA. Some non-BA workers must hold BA jobs.
  - *Clamped series* (main): such cells contribute $U_(j t) = 0$.
  - *Unclamped series*: such cells contribute negative $U_(j t)$.
  - The share of BA workers in such cells is reported as `fracBAinShortOccs`. The affected occupations are listed by year group in `fracUnderRequ_shortOccs_Yg.txt`.
]

#srcnote[`ue_requirements.jl`.]

= Case 2: CPS Share of Workers with a BA

Settings `:gradOccsFracBA`. Definition object `GradOccFracBA(0.3)`.

- For each occupation, compute the *share of workers with a BA or more* in the CPS.
- Measure it only in the *latest year group* (2016–2024). Apply that classification to all years.
- *Graduate occupation:* share $> 0.5$.

#warnbox[
  *Mismatch.* The settings declare a cutoff of 0.3 (`settings.jl:39`). That value is never used. The cutoff is hard-coded as `ubV = [0.5, 1.0]` in `grad_occs_by_frac_ba` (`prepare_data.jl:193`). The cutoff actually applied is *0.5*.
]

#srcnote[`add_grad_occs_by_frac_ba!` and `grad_occs_by_frac_ba` in `prepare_data.jl`; `group_occs_by_frac_ba` in `stats.jl`.]

= Case 3: NSCG

Settings `:nscg` (age $>= 24$).

All NSCG respondents are college graduates. So UE simply means "not in a graduate occupation." Two measures are used side by side.

== Occupation-based (`GradOccs`)

Hand classification of NSCG occupation codes:

- Major groups 1–5 (science and engineering occupations): graduate.
- Major group 6: graduate. Exception: minor group 61 is missing.
- Major group 7:
  - Minor groups 71–74: graduate.
  - Minor group 76: non-graduate.
  - Minor groups 75, 77: missing.
  - Minor group 78: occupations 781200 and 781300 are graduate; 783000 is missing; all others are non-graduate.

Minor-group labels have not been checked against the NSCG codebook.

#srcnote[`nscg_grad_occ` in `nscg_data.jl`.]

== Self-reported (`requireBA`)

- Job requires at least a BA in natural sciences, social sciences, *or* another field.
- True if any of `mgrnat`, `mgrsoc`, `mgroth` is "Y".

#srcnote[`nscg_require_ba` in `nscg_data.jl`.]

== Related variable (not a UE definition)

- `jobRelatedToDegree`: job is "closely" or "somewhat" related to degree.
- Used as a control in NSCG regressions.
