# Changelog

## Unreleased

- Preserve Ruby identifier encodings in named-call rules and baseline identities. Binary-encoded
  calls no longer crash unrelated rules. Review and regenerate older non-ASCII named-call baseline
  entries; existing ASCII fingerprints remain valid.
- Start each failed assertion with the rule: `Rule:` states it in one sentence with the patterns
  as written (internal wording, not API), `Because:` now comes here instead of at the end, and
  `Compiled:` shows each glob's regular expression. Violations are numbered, with continuation
  lines aligned (also those of a multi-line reason), and file pattern violations quote the pattern
  as written instead of its regular expression. CLI text prints the same header and numbering for
  each rule.
- Print every dependency and cycle reference as `path:line:column -> target   source as written`,
  replacing the "depends on forbidden file" sentences and the cycle path line; a cycle witness
  says "(witness, not exhaustive)" in its heading. Layer and slice violations list these lines
  under the `from -> to` edge they break. File and external module dependency violations say in
  their title whether the target is forbidden or outside the allowlist, for example
  `File dependency violation (forbidden file)`.
- Add the one-based character `column` (as editors count; a byte order mark does not count) and
  the source `text` as written, without comments, to `DependencyEvidence` and `ResolvedImport`.
  They are readers, not members: equality, `hash`, `to_h` and JSON reports are unchanged, and
  import-only analysis still leaves `edge.evidence` empty. Failure messages print the import
  locations in both modes.
- Count the columns of named calls, method declarations and parse errors in characters, as editors
  do, and without a byte order mark. They counted bytes, so they change on lines with non-ASCII
  text before the reported position. Baselines do not use columns.
- Explain empty tests: name the pattern as written, say why the check exists and how to turn it off.
  Empty class and class-metric selections say "class" (`EmptyTestViolation#subject_kind`), and
  pattern-defined slices report their definition instead of an unfiltered scope. A layer defined by
  several patterns joins them with "or" (`EmptyTestViolation#alternatives?`).
- Let one CLI configuration rule select nothing with `rule(name, allow_empty_tests: true) { ... }`.
  The CLI's empty-test message, in text and JSON `details`, names this switch for the failed rule.
- End failure messages, `format_violations` output and failed CLI text runs with one note that
  architecture rules record deliberate design decisions, unless every violation is an empty test.
  JSON reports and baselines do not include it.
- Describe violation types without a formatter by class name and their own message or simple
  fields, instead of "Unformatted violation type". A `message` that needs arguments or raises is
  skipped, so such a violation never makes formatting or a CLI check fail.
- Honor `FORCE_COLOR` after `NO_COLOR`: any value but `0` or `false` turns colors on, even for
  `TERM=dumb` or non-terminal output; `0` or `false` turns them off.
- Add the opt-in `extended_dependencies: true` (CLI `--extended-dependencies`), which resolves more
  static imports: `File.join` and double-quoted interpolation of the supported file-relative
  operands, and literal `send` and `__send__` (and `public_send` with a `Kernel` receiver) of
  `require`, `require_relative` and `load`. With constant analysis, literal
  `Object.const_get('A::B')`, `Db.const_get(:B)` and `'A::B'.constantize` also count as references.
  These edges can reveal previously missed violations, so the default graph is unchanged. Enabled
  CLI scopes report `extended_dependencies: true` and have their own baseline identity.
- Add `Filter#pattern` and `SliceProjection#definition`, which keep the pattern as written for
  messages; matching is unchanged.
- Add `cycle_reporting: :shortest` (CLI `--cycle-reporting shortest`), which reports only the
  shortest cycle through each file that is on a cycle instead of every elementary cycle, whose
  number can grow exponentially. Every file on a cycle still appears, in at most one cycle per
  file. Exhaustive output stays the default. Each shortest cycle is also an exhaustive one, so an
  exhaustive baseline accepts every reported cycle, but its other cycle entries become stale and
  fail `check --baseline`: write and check a baseline with the same mode.
- Keep the `because` reason when a rule is refined after it, for example with another
  `.in_folder(...)`, `.matching(...)` or `.layer(...)`; it was dropped.
- Stop aborting a check on bytes that are invalid in a file's encoding: in a comment scanned for
  `# archunit: ignore`, and in an import path, which now stays unresolved.

## 1.2.0 - 2026-11-28

Additive release over 1.1.0. Existing import-only checks and exhaustive cycle reporting remain
the defaults. The new class and call rules read source without running the application.

- Add file-scoped named method-call restrictions, with an optional bare-call mode, source
  coordinates in test and CLI output, and explicit occurrence-based baseline support.

- Add opt-in static Rails association dependencies for explicit literal `class_name` on supported
  model-body macros, with evidence, isolated baselines and CLI uncertainty counts. No Rails boot,
  automatic inflection, or change to existing default graphs.
- Keep an external import distinct from a same-named project file in dependency rules and graph
  reports. This can reveal previously missed violations, including in imports-only projects.
- Inspect declared classes by exact constant name, namespace, or bounded superclass ancestry.
  Keep reopened source sites and surface uncertain results without changing file dependency rules.
- Require written instance or singleton methods with a compatible call shape, reporting uncertainty
  as a failure rather than counting it as a supported signature or accepted debt.
- Lazily reuse immutable node/internal/external-edge views within each cached graph analysis
  across file and layer checks. Invalidation, per-rule filtering, callbacks and logging stay intact;
  views trade additional retained memory for less repeated projection work.
- Reuse one source-entry status, compile exclusion matching once, and build relative identifiers
  from directory children in a pruned iterative source walker, preserving sorted graph inputs.
- Fail closed on unreadable/disappearing included directory listings instead of inheriting Find's
  silent listing-error skip. Excluded trees are still pruned without opening their descendants.
- Refuse ambiguous POSIX source paths containing a literal backslash rather than checking a
  different file or silently passing. Ordinary Windows separators remain supported.
- Extend the existing extraction benchmark with allocation counts, full graph/evidence digests,
  and excluded-tree workloads; retain generous CI timing ceilings.
- Explain potentially misleading imports-only Rails preset passes in CLI text and JSON when no
  imports connect the selected files. Default rules, baselines and exit codes are unchanged.
- Add opt-in file cycle witnesses: one concrete path per cyclic group without enumerating all
  paths. Exhaustive output stays the default and is required for path-based baselines.
- Help readers choose an analysis mode, fix Reference navigation and narrow-screen code/contents
  layout in the documentation, and make the linked demo usable with the published gem.

## 1.1.0 - 2026-11-23

Additive release over 1.0.0. Import-only analysis remains the default; the CLI and Rails helpers
are opt-in. Existing RSpec/Minitest rules keep the 1.x API contract. Correctness fixes can reveal
previously missed dependencies, so review newly detected violations rather than suppressing them.

- Rework getting-started documentation with a concise README, preserved user guide, explicit
  published/development availability, canonical organization URLs and executable example/link checks.

- Compose layered, hexagonal and Rails folder presets from existing layer rules, with immutable
  pattern overrides, CLI integration, overlap errors and unchanged empty/source-analysis defenses.

- Add explicit CLI accepted-debt baselines with versioned structured fingerprints, one-to-one
  occurrence matching, stale-entry failures, strict JSON validation and safe explicit output.

- Expose additive CLI analysis scopes with source/uncertainty counts, truthful warm-cache reuse,
  unavailable values for unperformed/failed analysis, and explicit static-analysis limitations.

- Add immutable caller-owned source exclusions and CLI `--exclude-source`, applied consistently
  to graphs, source/coupling metrics and reports without editing target repositories.

- Add explicit static Rails `require_dependency` imports, separate helper search-root priority,
  and CLI `--rails-imports` / repeatable `--load-path` options without booting Rails.

- Fold a bounded, source-aware whitelist of file-relative import expressions without evaluating
  source, including RestClient-style `File.dirname(__FILE__) + '/feature'` imports.

- Record namespace-owner dependencies in qualified class/module declarations and constant writes
  in expanded analysis, preserving lexical lookup, ambiguity handling, and source evidence.

- Recognize `load(path, wrap)` dependencies and count dynamic/variadic wrapped paths as unresolved,
  without reusing stale local strings across effectful wrap expressions or block conversions.

- Add an opt-in `archunit` executable with non-destructive configuration initialization, named
  Checkable rules, check/explain commands, text or versioned JSON diagnostics, and explicit
  success/violation/error exit codes.

- Add isolated Linux performance studies and a bounded semantic evaluation for maintainers;
  these do not add a runtime analyzer dependency or claim full method/protocol semantics.

## 1.0.0 - 2026-10-26

First stable API baseline. The previously unreleased 0.0.2 development work is included here;
0.0.1 remains the preceding published version. See the user guide's migration notes before upgrading.

- Fail closed on malformed included Ruby in dependency graphs and AST metrics, with structured
  source diagnostics and profile counters instead of silently treating incomplete analysis as clean.

- Add development-only locked dependency scanning with advisory refresh, fail-closed health checks,
  Windows path normalization, and retained CI reports.

- Avoid stack overflows in strongly-connected-component detection, elementary-cycle traversal,
  and blocked-vertex propagation on deep dependency graphs.
- Skip symlinked source entries and enforce canonical project boundaries for direct file metadata.
- Reuse source-entry file status instead of repeating separate directory and file probes.
- Validate version/changelog/lock consistency in CI and require prepared release metadata before
  RubyGems publication.
- Enforce the unchanged coverage thresholds on runtime library source only, with a real-report
  regression check that excludes loaded specs, benchmarks, and scripts from the denominator.

- Apply bounded project-root `.archignore` exclusions consistently to dependency graphs and metrics,
  with cache invalidation, cross-platform glob handling, and configuration safety checks.

- Add immutable `.because(...)` explanations to every executable rule and shared assertion output.

- Add opt-in debug inspection of project roots, graphs, and selected files on cold and cached checks.
- Log passing metric values without repeating custom calculations.
- Document verbosity, CI log artifacts, and existing colored violation reports.

- Add opt-in project constant-reference dependencies with lexical lookup and conservative ambiguity handling.
- Index lexical, qualified, and root-qualified `||=` declarations in expanded analysis without
  executing source or changing import-only mode.
- Infer import paths from safely known local literal strings without evaluating application code.
- Preserve dependency source evidence in expanded mode through graph merging and JSON reporting,
  while keeping import-only edge values compatible with existing consumers.
- Support check options on metric measurements and add installed-gem extraction regression checks.
- Make trailing folder globs such as `app/api/**` include the named folder itself.
- Validate the README quickstart as a passing and failing end-to-end architecture test.
- Add a curated API guide, reliable Markdown rendering, responsive documentation navigation, and
  documentation quality checks.
- Add the ArchUnitRuby family logo, social preview, and repository community health files.
- Discover adjacent `lib` directories in multi-gemspec repositories without evaluating gemspecs.
- Support validated, project-local custom load paths through `CheckOptions`.
- Add cold/warm extraction profiling, a reproducible benchmark, and resolution caching.

## 0.0.1 - 2026-08-11

Initial executable prototype.

- Analyze Ruby dependencies expressed with `require`, `require_relative`, `autoload`, and `load`.
- Enforce file, layer, slice, PlantUML, and custom-predicate architecture rules.
- Measure count, cohesion, coupling, instability, abstractness, and main-sequence metrics.
- Export dependency graphs and metric reports in machine-readable and visual formats.
- Integrate with RSpec, Minitest, or framework-neutral assertions.
- Provide per-check logging, selector exclusions, generated API documentation, and Ruby 3.3+
  compatibility.
