# ArchUnitRuby - Architecture Testing

<div align="center">
  <img src="assets/logo-rounded.png" width="160" alt="ArchUnitRuby">
  <p>
    <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-blue.svg"></a>
    <a href="https://github.com/dragonsec-ai/ArchUnitRuby/actions/workflows/ci.yml"><img alt="Build and tests" src="https://img.shields.io/github/actions/workflow/status/dragonsec-ai/ArchUnitRuby/ci.yml?branch=main&amp;label=build%20%26%20tests"></a>
    <a href="https://rubygems.org/gems/archunit"><img alt="RubyGems version" src="https://img.shields.io/gem/v/archunit.svg"></a>
    <a href="https://clickgems.clickhouse.com/dashboard/archunit"><img alt="Gem downloads" src="https://img.shields.io/gem/dt/archunit.svg"></a>
    <img alt="Ruby 3.3 or newer" src="https://img.shields.io/badge/Ruby-3.3%2B-CC342D?logo=ruby&amp;logoColor=white">
  </p>
</div>

**Architecture rules for Ruby, enforced in your tests.** Keep dependency boundaries explicit, catch
cycles, enforce conventions, measure code quality, and generate architecture diagrams—with readable
rules in RSpec, Minitest, or plain Ruby. ArchUnitRuby analyzes source with Prism without booting
your application. It is the Ruby member of the [ArchUnitEverything family](#community).

_Inspired by the amazing ArchUnit library but we are not affiliated with ArchUnit._

[Quickstart](#-5-min-quickstart) • [Setup](#-setup) • [Demo](#-demo) • [Use Cases](#-use-cases) • [Examples](#-example-repositories) • [Features](#-features) • [Limitations](#-limitations) • [Contributing](#-contributing) • [User guide](GUIDE.md) • [API contract](API.md) • [Documentation](https://dragonsec-ai.github.io/ArchUnitRuby/)

<a id="quickstart"></a><a id="-5-min-quickstart"></a>

## ⚡ 5 min Quickstart

### 1. Install

Ruby 3.3+ is required. Add ArchUnitRuby to your test dependencies:

~~~ruby
# Gemfile
group :test do
  gem 'archunit', '~> 1.2.0'
  gem 'rspec' # Omit this line if RSpec is already in your bundle.
end
~~~

~~~sh
bundle install
~~~

RSpec and Minitest are optional integrations, not runtime dependencies of the gem.
Already using Minitest? Keep your existing setup and use `assert_passes(rule)`; see [Setup](#-setup).

### 2. Write your first architecture test

For this example, use two ordinary source files:

~~~text
app/
  api/request.rb       # class Request; end
  database/store.rb    # class Store; end
spec/
  architecture_spec.rb
~~~

Create `spec/architecture_spec.rb`. Change the folder patterns to match your project.

<!-- example:quickstart-spec -->
~~~ruby
require 'archunit'

RSpec.describe 'Architecture' do
  it 'keeps the API away from the database' do
    rule = ArchUnit.project_files.in_folder('app/api/**')
                   .should_not.depend_on_files.in_folder('app/database/**')
                   .because('Keep persistence behind the service boundary')

    expect(rule).to pass
  end
end
~~~

~~~sh
bundle exec rspec spec/architecture_spec.rb
~~~

No special CI service is required: run architecture specifications with your normal tests.

### 3. See it catch a dependency

Add this line to `app/api/request.rb` and rerun the test:

~~~ruby
require_relative '../database/store'
~~~

The test fails with concrete file evidence (the complete message is under
[Informative Error Messages](#-informative-error-messages)):

~~~text
File dependency violation
File 'app/api/request.rb' depends on forbidden file 'app/database/store.rb'.
~~~

Remove that dependency in this small fixture to return to green. In an application, refactor
the interaction through your intended service boundary instead of merely suppressing the test.
In a long-lived process, clear the graph cache after source edits; separate RSpec runs start fresh.

<a id="documentation"></a>

### Documentation

- [User guide](GUIDE.md): recipes, project discovery, exclusions, Ruby analysis, CLI, and migration.
- [API contract](API.md): exact behavior, options, report formats, and errors.
- [Online documentation](https://dragonsec-ai.github.io/ArchUnitRuby/): getting started, guides,
  and searchable source-generated reference; follows `main`.
- [Changelog](CHANGELOG.md), [contributing](CONTRIBUTING.md), [security](SECURITY.md),
  [support](SUPPORT.md), and [release process](https://github.com/dragonsec-ai/ArchUnitRuby/blob/main/.github/RELEASING.md).

## Architecture rules

- Architecture tests (ArchUnitRuby) in `spec/architecture_spec.rb` record deliberate design decisions, such as which folders may depend on which. They run with the normal test suite (`bundle exec rspec`).
- If one fails, change the code to satisfy it. Change, skip or loosen a rule only if your task includes that.

Adapt the path and the command to your project. Give your rules a reason with `.because(...)`:
whoever fixes a violation, person or agent, then sees why the rule exists.

<a id="-setup"></a>

## 🚐 Setup

Add the gem to your test group as shown in the [Quickstart](#quickstart) and run `bundle install`.
ArchUnitRuby needs Ruby 3.3 or newer; its only runtime dependencies are `prism`, `json` and `csv`.

<a id="availability"></a>

### Release status

| Version | Capabilities |
| --- | --- |
| `1.0` | Fluent file/layer/slice rules, cycles and naming, metrics, graph/diagram exports, RSpec/Minitest integrations, opt-in constant-file analysis |
| `1.1` | Everything in 1.0, plus CLI, analysis diagnostics, accepted-debt baselines, architecture presets, Rails helper imports, caller-owned source exclusions, and further extraction fixes |
| `1.2` | Named-call rules, selectors for declared classes, method-signature rules, compact cycle reports, and opt-in Rails association analysis |

This guide and its installation example target the **1.2 series**. Check
[RubyGems](https://rubygems.org/gems/archunit) for published versions; the documentation site
follows `main` and can be ahead of the registry during release preparation.
Installing 1.0.0 does not provide the CLI or other 1.1 additions. See the
[changelog](CHANGELOG.md) and [1.x compatibility contract](API.md#compatibility) before upgrading.

### Test frameworks

| Integration | Assertion |
| --- | --- |
| RSpec | `expect(rule).to pass` |
| Minitest | `assert_passes(rule)` |
| Plain Ruby | `ArchUnit.assert_passes(rule)` |

`check` returns structured violations; framework integrations turn them into test failures.
Each assertion also accepts check options, such as `expect(rule).to pass(options)` or
`assert_passes(rule, options)`; see [Debug Logging & Configuration](#-debug-logging--configuration).

**RSpec:** `require 'archunit'` in a spec file or `spec_helper.rb` adds the `pass` matcher.

**Minitest:** require Minitest before ArchUnitRuby. `assert_passes` is added to
`Minitest::Assertions` only when Minitest is already loaded, so put `require 'minitest/autorun'`
above `require 'archunit'`.

**Plain Ruby and other frameworks:** `ArchUnit.assert_passes(rule)` raises
`ArchUnit::AssertionFailure` with the formatted report. To build your own integration, call
`rule.check` and format the returned violations with `ArchUnit.format_violations`.

<a id="demo"></a><a id="-demo"></a>

## 🎬 Demo

See ArchUnitRuby in action in the same screencast featured on the
[ArchUnit Ruby page](https://www.archunit.net/ruby/).

[![Watch the ArchUnitRuby demo on YouTube](https://i.ytimg.com/vi/yMbZWEv8DJA/hqdefault.jpg)](https://www.youtube.com/watch?v=yMbZWEv8DJA)

[Watch on YouTube](https://www.youtube.com/watch?v=yMbZWEv8DJA)

<a id="-use-cases"></a>

## 🐹 Use Cases

Three architecture presets (1.1+) cover common layouts. Each one is a lazy, immutable named-layer
rule, so it works with RSpec, Minitest, the CLI and `.because(...)` like any other rule:

| Architecture | Rule | Default layers and allowed directions |
| --- | --- | --- |
| Layered application | `ArchUnit.architecture_preset(:layered)` | `app/api/**` → `app/services/**` → `app/db/**`, no skipping |
| Hexagonal (ports and adapters) | `ArchUnit.architecture_preset(:hexagonal)` | `app/adapters/**` → `app/application/**` → `app/domain/**`; adapters may also use the domain |
| Rails application | `ArchUnit.architecture_preset(:rails)` | `app/controllers/**` → `app/services/**` → `app/models/**`; controllers may also use models |

Override the folders with `ArchUnit::PresetOptions`, or describe any other policy with
`project_layers`. [Presets guide](GUIDE.md#presets) · [Preset contract](API.md#presets)

- **Rails and other autoloaded apps:** the default `:auto` analysis uses `:imports_and_constants`
  for Rails and Zeitwerk projects, because Zeitwerk code often has no explicit `require`. Pass
  `dependency_analysis: :imports_and_constants` for other autoloaded code. See
  [Choosing the analysis mode](#analysis).
- **Existing codebases with known violations:** record them in a reviewed baseline; new violations
  and stale entries for fixed debt still fail the check. See [CLI and gradual adoption](#development-cli).
- **Documenting an architecture:** export dependency graphs as Mermaid, DOT, D2, JSON, CSV or
  offline HTML, or check slices against a PlantUML component diagram. See [Features](#capabilities).

<a id="example-project"></a><a id="-example-repositories"></a>

## 🐲 Example Repositories

- **[Ruby RAG example](https://github.com/TristanKruse/ArchUnitRuby-TestRepo-RAG)**: a small
  layered application with intentional architecture violations. Use it for a hands-on walkthrough;
  its tests also run against the current checkout in our CI.
- **[RSpec example](https://github.com/LukasNiessen/ArchUnitRuby-RSpec-Example)**: RSpec specs with
  passing and deliberately violated rules, installed from RubyGems. It pins the pre-1.0 `0.0.1`
  release; read the [migration notes](GUIDE.md#migration) before copying its setup.

## 🏢 Used By

Organizations whose public repositories use the ArchUnit family of libraries:

- **Neo4j Labs** (ArchUnitTS): [neo4j-labs/nams-plugins](https://github.com/neo4j-labs/nams-plugins)
- **ICTU** (ArchUnitPython): [ICTU/quality-time](https://github.com/ICTU/quality-time)
- **GRAIL lab, Université Laval** (ArchUnitPython): [GRAAL-Research/deepparse](https://github.com/GRAAL-Research/deepparse)
- **Intealth** (ArchUnitTS): [intealth-mda/axc](https://github.com/intealth-mda/axc)
- **agridata.ch** (ArchUnitTS): [agridata-ch/frontend](https://github.com/agridata-ch/frontend)
- **Hikari Systems** (ArchUnitRust): [Hikari-Systems/payment-data-service](https://github.com/Hikari-Systems/payment-data-service)

See the [full list in the ArchUnitTS README](https://github.com/LukasNiessen/ArchUnitTS#-used-by).

_Compiled from public GitHub repositories in December 2026. A listing does not imply endorsement. To be added or removed, please open an issue._

<a id="capabilities"></a><a id="-features"></a>

## 🐣 Features

| Capability | Public entry point | Details |
| --- | --- | --- |
| File boundaries, external modules, naming, locations, custom predicates | `project_files` | [File rules](API.md#file-rules) |
| Directed dependency cycles, reported as the shortest cycle through each file | `project_files.should.have_no_cycles` | [Cycle checks](API.md#file-rules) |
| Restrict calls by name in selected files | `should_not.contain_calls_named` — **1.2+** | [Named-call rules](API.md#named-method-calls) |
| Select declared classes and require specific method signatures | `project_classes` — **1.2+** | [Class and method rules](API.md#class-declarations) |
| Named-layer allowlists and blocklists | `project_layers` | [Layer rules](API.md#layer-rules) |
| Component slices and PlantUML conformance | `project_slices` | [Slices and diagrams](API.md#slices) |
| Mermaid, DOT, D2, JSON, CSV, and offline HTML reports | `project_graph` | [Graph reports](API.md#graph-reports) |
| Counts, cohesion, coupling, distance, and custom thresholds | `metrics` | [Metrics](API.md#metrics) |
| Layered, hexagonal, and Rails presets | `architecture_preset` — **1.1+** | [Preset contract](API.md#presets) |

Builders are immutable and lazy: assembling a rule does not scan the project. Terminal calls
such as `check`, `measure`, `snapshot`, and exports perform the work.

### Circular Dependencies

<!-- example:cycle-rule -->
~~~ruby
rule = ArchUnit.project_files.in_path('app/**/*.rb').should.have_no_cycles
ArchUnit.assert_passes(rule)
~~~

By default a failing cycle rule reports the shortest cycle through each file on a cycle. With
`ArchUnit::CheckOptions.new(cycle_reporting: :witness)` (1.2+) it reports one concrete cycle per
cyclic group instead; either way the whole selection is checked.

### Dependency Graph Reports

<!-- example:graph-report -->
~~~ruby
report = ArchUnit.project_graph.collapse_to_folder_depth(2).titled('Application dependencies')
report.export_as_html('reports/architecture.html')
puts report.to_mermaid
~~~

Narrow a report with `focus_on`, `reachable_from` or `dependents_of`. Every format has an in-memory
`to_<format>` and an `export_as_<format>(path)` terminal.

### Code Metrics

<!-- example:metric-rule -->
~~~ruby
rule = ArchUnit.metrics.in_path('app/services/**/*.rb')
               .count.method_count.should_be_below_or_equal(20)
ArchUnit.assert_passes(rule)
~~~

Count metrics cover methods, fields, lines, statements, imports, classes and top-level functions.
Cohesion includes LCOM96a, LCOM96b, LCOM1-5 and LCOM*; dependency metrics include abstractness,
instability and main-sequence distance. Zone guards detect the zones of pain and uselessness, and
`export_as_html` writes an offline metrics report.

See the [user guide](GUIDE.md#recipes) for layer/slice policies, custom predicates, logging,
report queries, and complete examples.

## 🔎 Pattern Matching System

String patterns are anchored globs. Paths are project-relative and use `/` separators on every
platform:

| Pattern | Matches |
| --- | --- |
| `*` | Any characters within one path segment |
| `**` | Zero or more path segments |
| `?` | One character other than `/` |

A trailing folder glob such as `app/api/**` includes the `app/api` folder itself and every
descendant folder. All pattern selectors except the exact `in_file` also accept regular
expressions. Slices name each slice after the `(**)` capture, or after the first capture group with
`defined_by_regex`.

Every selector accepts `except:` in the same call, for example
`in_path('app/**/*.rb', except: ['app/generated/**', 'schema.rb'])`. To keep generated or
out-of-scope files out of every graph and file metric, list them in a `.archignore` at the project
root. A selector that matches no files fails with `EmptyTestViolation` instead of passing silently.

[Selectors and exclusions](GUIDE.md#projects) · [Common rule shape](API.md#grammar)

<a id="analysis"></a>

## 🔬 Choosing the Analysis Mode

`:imports` checks supported static `require`, `require_relative`, `autoload`, and `load` calls.
`:imports_and_constants` also resolves constant references, which is how Rails and Zeitwerk code
depends on other files. The default, `:auto`, picks one for each project root:

| Your project | `:auto` uses | Why |
| --- | --- | --- |
| Rails app (`config/application.rb`), or a project whose lockfile shows it depends on `rails`, `railties` or `zeitwerk` itself | `:imports_and_constants` | Cross-layer constant uses usually have no explicit import. |
| Any other gem or app | `:imports` | Checks the declared dependencies without building a constant index. |

Up to 1.2 the default was always `:imports`, so rules on Rails apps passed without seeing most
dependencies. Pass a mode explicitly to override the choice, for example to analyse constants in
another autoloaded project:

<!-- example:expanded-options -->
~~~ruby
rule = ArchUnit.project_files.in_folder('app/api/**')
               .should_not.depend_on_files.in_folder('app/database/**')
options = ArchUnit::CheckOptions.new(dependency_analysis: :imports_and_constants)
violations = rule.check(options)
~~~

Expanded analysis builds a project-wide constant index and resolves references on a cold check.
Expect extra time and memory, especially on large projects; repeated checks can reuse the cached
graph. A green result still is not proof of runtime behavior: ambiguous and dynamic lookups, and
constants supplied by classes outside the project, can remain unresolved. Verify your rule against a known violation before relying on it in CI.
[Resolution details](GUIDE.md#analysis) · [Options and caching](API.md#check-options)

<a id="development-cli"></a>

## 💻 CLI and Gradual Adoption (1.1+)

These commands require ArchUnitRuby 1.1 or newer. They are not available in 1.0.0.

~~~sh
bundle exec archunit init
# Review and customize the generated .archunit.rb before running it.
bundle exec archunit check
bundle exec archunit check --format json --dependency-analysis imports
bundle exec archunit explain
~~~

The CLI composes the same rules as your tests. It reports source/uncertainty diagnostics without
turning unknowns into a semantic-coverage percentage. `explain` lists configuration; it does not
prove that rules passed.

For gradual adoption, explicitly record reviewed violations:

~~~sh
bundle exec archunit baseline --output .archunit-baseline.json
bundle exec archunit check --baseline .archunit-baseline.json
~~~

Every rule still runs. New violations and stale entries for fixed debt fail the check.
An `accepted` result is not a clean `passed` result. Review baseline changes; do not regenerate
them blindly in CI. Presets compose existing layer rules and retain empty-layer and overlap guards.

**Trust boundary:** `.archunit.rb` is executable Ruby, including during `explain`. For an untrusted
repository, use your own trusted `--config` file. The analyzer does not automatically execute
target source, Gemfiles/gemspecs, tests, or Rails boot; your own Bundler/configuration code still
has normal Ruby behavior.

[CLI contract](API.md#cli) · [Baseline contract](API.md#baselines) · [Presets](GUIDE.md#presets)

<a id="-informative-error-messages"></a>

## 📢 Informative Error Messages

A failing rule reports how many violations it found and numbers each one with its evidence. This
rule:

~~~ruby
ArchUnit.project_files.in_folder('app/api/**')
        .should_not.depend_on_files.in_folder('app/database/**')
        .because('Keep persistence behind the service boundary')
~~~

fails like this when `app/api/request.rb` requires `app/database/store.rb`:

~~~text
Found 1 architecture violation:

  1. File dependency violation
     File 'app/api/request.rb' depends on forbidden file 'app/database/store.rb'.

Because: Keep persistence behind the service boundary
~~~

`.because(...)` adds the `Because:` line to failed RSpec, Minitest and `ArchUnit.assert_passes`
assertions, so whoever fixes the violation sees why the rule exists.

Colors are used only on a terminal: failure headings are bold red and violation headings yellow.
`NO_COLOR` or `TERM=dumb` turns them off, and output that is not a terminal stays plain, so CI logs
and coding agents get plain text. To format violations yourself, use
`ArchUnit.format_violations(violations, color: false)`; `bundle exec archunit check --format json`
(1.1+) reports rule names, rationales and violations as JSON.

<a id="-debug-logging--configuration"></a>

## 📝 Debug Logging & Configuration

Pass an `ArchUnit::CheckOptions` to `rule.check`, to any assertion, or to the RSpec matcher:

| Option | Default | Effect |
| --- | --- | --- |
| `allow_empty_tests` | `false` | Let a selector that matches nothing pass |
| `clear_cache` | `false` | Rebuild the cached dependency graph for this check |
| `dependency_analysis` | `:auto` | `:imports_and_constants` also follows project constant references; `:auto` picks it for Rails and Zeitwerk projects, else `:imports` |
| `load_paths` | `[]` | Extra project-contained source roots for resolving imports |
| `source_exclusions` (1.1+) | `[]` | Extra project-relative globs to leave out, without editing `.archignore` |
| `rails_imports` (1.1+) | `false` | Recognize static `require_dependency` calls |
| `rails_associations` (1.2+) | `false` | Follow literal `class_name:` values in supported Active Record associations |
| `cycle_reporting` (1.2+) | `:shortest` | `:exhaustive` lists every elementary cycle; `:witness` reports one concrete cycle per cyclic group |
| `logging` | `nil` | An `ArchUnit::LoggingOptions` value for this check |

Logging is off by default and belongs to one check; there is no process-wide configuration.
`ArchUnit::LoggingOptions.new(level: :debug, output_directory: 'tmp/archunit-logs')` writes to
`$stderr` and to timestamped `archunit-*.log` files. Levels are `:debug`, `:info`, `:warn` and
`:error`; at `:debug` the log lists the project root, every discovered file, every dependency with
its import kind, the selected files and all metric values.

Dependency graphs are cached per process and per analysis settings. Separate test runs start
fresh; in a long-lived process, pass `clear_cache: true` or call `ArchUnit.clear_graph_cache` after
editing source.

[Logging and failure reports](GUIDE.md#logging) · [Options and caching](API.md#check-options)

## 🔲 Core Modules

| Module | Responsibility |
| --- | --- |
| `lib/archunit/extraction/` | Finds the project, walks its source and parses it with Prism into the dependency graph and the declaration and call facts |
| `lib/archunit/common/` | Shared kernel: patterns, filters, check options, logging, graph and projection types |
| `lib/archunit/files/` | File rules: dependencies, external modules, naming and location, cycles, custom predicates, named calls |
| `lib/archunit/layers/` | Named-layer policies and architecture presets |
| `lib/archunit/slices/` | Slice rules and PlantUML diagrams |
| `lib/archunit/graph/` | Dependency graph reports in DOT, Mermaid, D2, CSV, JSON and HTML |
| `lib/archunit/metrics/` | Count, cohesion and distance metrics, thresholds and HTML reports |
| `lib/archunit/classes/` | Declared-class selection and method-signature rules |
| `lib/archunit/testing/` | Failure formatting and the RSpec and Minitest integrations |
| `lib/archunit/cli/` | The `archunit` command and violation baselines |
| `lib/archunit/error/` | `TechnicalError`, `SourceParseError` and `UserError` |

## 🕵️ Technical Deep Dive

Every check runs the same pipeline:

~~~text
SOURCE  ->  EXTRACT  ->  PROJECT  ->  ASSERT  ->  REPORT
~~~

Extraction finds the project root from a `Gemfile` or gemspec, parses each included file with
Prism once per graph build, and turns supported imports (plus constant references when the
analysis mode includes them, and the opt-in Rails forms) into file-level edges. Projection
relabels those edges as files, layers or slices; assertion
compares them with the rule and returns violations as data; reporting turns violations into test
failures, messages or diagrams. No target source, Gemfile, gemspec, initializer or `const_missing`
hook is executed. [What ArchUnitRuby extracts](GUIDE.md#analysis) · [Conventions](AGENTS.md)

### ArchUnitRuby uses ArchUnitRuby

The library dogfoods its own architecture in `spec/architecture_spec.rb`: `common` is isolated,
domain modules cannot depend on one another, implementation files cannot depend on the public
surface, and the complete library graph must remain cycle-free. CI checks Ruby 3.3/3.4/4.0 on Linux
and Ruby 4.0 on Windows, gates runtime-library coverage at 98% line / 90% branch, validates docs
and package installation, and runs security checks. Coverage measures executed test paths, not Ruby
semantic completeness or a guarantee that no bugs remain.

Four pinned production-library canaries—Rack, Rake, RSpec Core, and RestClient—exercise passing
and deliberately failing policies. A broader 50-repository source audit and the separate
[Linux performance study](https://github.com/dragonsec-ai/ArchUnitRuby/blob/main/benchmark/study/README.md)
provide bounded evidence, not upstream architecture/security judgments or a universal speed claim.

<a id="limitations"></a><a id="-limitations"></a>

## 🚧 Limitations

- Empty subject selections fail by default; they are usually a typo, not a clean architecture.
- Malformed included Ruby raises `SourceParseError`. Exclude identified generator templates
  explicitly; a rule selector does not narrow whole-project source discovery.
- Runtime-derived imports, ambiguous constants, constants inherited from outside the project, and
  metaprogramming can stay unresolved. Passing a policy describes the resolved static model—not complete runtime behavior.
- Whole-project exclusions and rule selectors serve different purposes. Source symlinks are skipped;
  cached graphs require explicit clearing after edits in a long-lived process.
- Full method-call/signature protocols and semantic component selectors are **not shipped**.
  The [semantic evaluation](https://github.com/dragonsec-ai/ArchUnitRuby/blob/main/design/semantic-boundaries.md)
  is a decision record, not feature parity. Opt-in exhaustive cycle enumeration can be very
  expensive on dense graphs; the default reports the shortest cycle through each file.

[Full analysis contract](GUIDE.md#analysis) · [Errors and troubleshooting](API.md#errors)

<a id="-contributing"></a>

## 🦊 Contributing

Contributions are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) covers the development workflow and
pull requests; [AGENTS.md](AGENTS.md) covers architecture, naming and fluent-API conventions.

To work on the library:

~~~sh
git clone https://github.com/dragonsec-ai/ArchUnitRuby.git
cd ArchUnitRuby
bundle install
bundle exec rake
bundle exec rake docs
~~~

`bundle exec rake` validates release metadata, then runs the randomized RSpec suite and RuboCop;
`bundle exec rake docs` builds the documentation site and checks its links. Behavior changes need a
[changelog](CHANGELOG.md) entry, and releases follow the
[release process](https://github.com/dragonsec-ai/ArchUnitRuby/blob/main/.github/RELEASING.md).

<a id="community"></a>

## 💟 Community

### Maintainers

Maintained by [Tristan Kruse](https://github.com/TristanKruse) and
[Lukas Niessen](https://github.com/LukasNiessen), with our
[contributors](https://github.com/dragonsec-ai/ArchUnitRuby/graphs/contributors).

### Questions

Questions and feature requests belong in [GitHub Issues](https://github.com/dragonsec-ai/ArchUnitRuby/issues);
[SUPPORT.md](SUPPORT.md) lists what to include. Report vulnerabilities through
[SECURITY.md](SECURITY.md), never in a public issue.

### The ArchUnit family

Part of the ArchUnitEverything family alongside
[ArchUnitTS](https://github.com/LukasNiessen/ArchUnitTS) and
[ArchUnitPython](https://github.com/LukasNiessen/ArchUnitPython).

## 📄 License

This project is under the [MIT license](LICENSE).
[Download analytics](https://clickgems.clickhouse.com/dashboard/archunit) count package fetches,
not unique users.
