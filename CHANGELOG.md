# Changelog

## Unreleased

- Analyse constant references by default in Rails and Zeitwerk projects. The new default,
  `dependency_analysis: :auto` (`--dependency-analysis auto`), picks `:imports_and_constants` for a
  project root with `config/application.rb`, or whose `Gemfile.lock`/`gems.locked` lists `rails`,
  `railties` or `zeitwerk` among its DEPENDENCIES or as a requirement of its own PATH gems, and
  `:imports` for every other project. Up to 1.2.0 the default was always `:imports`, which saw
  almost none of a Rails app's dependencies, so boundary rules passed without checking anything
  (Mastodon: 0 of the 127 layer violations that packwerk reports; now all 127). Rails rules can now
  report real violations, and cold checks of large Rails apps take more time and memory
  (Discourse: about 10 s and 1.1 GB instead of 7 s and 60 MB). An explicit mode is honoured
  unchanged. `archunit check --baseline` keeps the mode its entries were recorded with unless
  `--dependency-analysis` is given, so existing baselines keep matching.
- Report the shortest cycle through each file on a cycle by default (`cycle_reporting: :shortest`,
  `--cycle-reporting shortest`), each cycle once. Up to 1.2.0 the default listed every elementary
  cycle, which grows exponentially: with constant analysis, `in_path('app/**/*.rb')` on Mastodon
  or Discourse did not finish within 90 and 120 seconds at 1 and 4 GB, against under 0.2 seconds
  now. Fewer cycle violations are reported for the same graph; a rule passes or fails exactly as
  before. Pass `cycle_reporting: :exhaustive` for the old list. The CLI keeps exhaustive reporting
  for `baseline` and `check --baseline` unless `--cycle-reporting` is given, so existing baselines
  keep matching.
- Resolve unqualified constants in subclasses, in classes and modules that `include`, `prepend` or
  `extend` a module, and in `class << self` bodies, in Ruby's lookup order: lexical scopes, then
  the superclasses and mixins the project declares, then the top level. Up to 1.2.0 expanded
  analysis dropped these references, so most Rails models, concerns and jobs reported no constant
  dependencies at all. A `const_set` whose name cannot be read still stops the top-level fallback in
  its namespace. Newly resolved references can reveal previously missed violations.
- Choose one owner for a constant declared in several files, as Zeitwerk does: the file whose path
  names it, else the only file whose body does more than nest declarations; test files never take
  ownership. Up to 1.2.0 every such constant was ambiguous and its references were dropped, which
  hid dependencies on reopened models such as `User` and on namespaces such as Discourse's `Jobs`.
  Project files that reopen Ruby or locked-gem constants (`String` in `lib/core_ext`,
  `ActiveRecord::Base` in an initializer) no longer own them, which removes false edges.
- With `rails_associations: true`, derive the class of an association without `class_name:` from
  its name as Rails does (`has_many :payments` means `Payment`), using ActiveSupport's default
  inflections; follow project superclass chains to Active Record, so STI subclasses count; and
  merge literal `with_options` into the calls inside. Up to 1.2.0 these associations were counted
  as unresolved and created no edge.
- Skip the built-in tool folders `build`, `coverage`, `dist`, `log`, `pkg`, `tmp` and `vendor`
  only at the project root. Up to 1.2.0 they were skipped at any depth, so domain folders such as
  `app/models/vendor` or `lib/gitlab/ci/build` were silently left out of every rule. Dot folders,
  `node_modules` and `vendor/bundle` are still skipped at any depth. Newly analysed files can
  reveal previously missed violations; `source_exclusions: ['vendor/']` restores the old scope for
  one name.
- Preserve Ruby identifier encodings in named-call rules and baseline identities. Binary-encoded
  calls no longer crash unrelated rules. Review and regenerate older non-ASCII named-call baseline
  entries; existing ASCII fingerprints remain valid.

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
