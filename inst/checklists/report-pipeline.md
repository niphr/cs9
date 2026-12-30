# Checklist for report and export pipeline changes

Use this checklist before changing or reviewing a CS9 implementation that
builds tables, figures, reports, files or delivery jobs. It is for both humans
and coding agents. Apply it to the producer and every consumer, not only to
the function that raised an error.

## Keys and contracts

- [ ] Bind data, tables, figures and report sections by stable semantic keys
  (such as disease, source, measure and population), never row numbers,
  list indices, file order or display labels. Use composite keys where one
  identifier is not unique; keep display order and translated labels separate.
- [ ] Check key uniqueness, join cardinality and the required schema at each
  boundary. Distinguish absent data from zero. Define how optional, missing,
  duplicate, unknown and newly added keys behave; make incompatible or
  ambiguous input fail with an actionable error rather than guessing a match
  or silently falling back to position.
- [ ] Derive table separators and grouping from the actual group membership.
  Do not assume a fixed number of rows, a particular order, or contiguous
  groups unless the contract explicitly requires and checks that order.
- [ ] Inspect all readers of a saved artifact, including report templates.
  Preserve the semantic keys across serialization and rendering. For a
  changed artifact schema, explicitly support compatible old artifacts or
  reject them and explain how to regenerate or migrate them.

## Regression cases

- [ ] Give each synthetic group a distinct value or marker. Shuffle input
  rows and group order; remove a middle group, add a new one, split a group
  across nonconsecutive rows, and include single-row and empty cases where
  valid. Also test rejected duplicate or incompatible keys.
- [ ] Assert output semantics: each expected marker, value, unit, label and
  figure must appear in the correct section, and a missing group must not be
  replaced by its neighbour. Assert correct grouping and ordering where they
  are part of the contract. A successful render, a nonempty file, or row and
  file counts alone do not establish correctness.

## Safe end-to-end and parity tests

- [ ] Run the task through its real entry point (for example
  `ss$run_task("task_name")`): producer -> saved artifact -> actual reader and
  renderer -> delivery adapter. Read back and inspect the actual artifacts and
  the generated report. Use the production code path with simulated sources,
  a temporary directory, SQLite under `tempdir()`, and a fake delivery sink
  that captures recipients, links or attachments without sending them.
  See `vignette("synthetic-data", package = "cs9")`; synthetic database mode
  is not by itself a guarantee that every downstream side effect is disabled.
- [ ] Verify that production database writes, network publication and real
  emails are disabled or replaced by test doubles before running the test.
  Exercise the failure path too: an invalid artifact or failed render must
  not publish or deliver a partial, stale or mislabelled report.
- [ ] When replacing a legacy pipeline, compare old and new outputs on
  identical frozen inputs, reference dates, settings and relevant versions.
  Compare by semantic keys and the rendered sections, not just totals or
  byte equality. Record intended differences and tolerances explicitly.

## Evidence for completion

- [ ] Report separately: code and regression tests, CI, export success, report
  rendering and semantic checks, and production delivery/recovery. Do not
  infer a green production job from a passing test or successful merge. State
  which checks were actually run, with the relevant version, input and
  output evidence, and which remain unverified.
- [ ] After an authorised deployment, verify the affected run itself and the
  expected artifact(s) and delivery status. A production job recovering is
  distinct from a change passing tests. Never trigger or send a production
  report merely to check a change.
