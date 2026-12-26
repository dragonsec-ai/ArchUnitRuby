# ArchUnitRuby user guide

Recipes and operational details for the 1.x API, including the additions in 1.1 and 1.2.
Start with the [README](README.md#quickstart), use this guide for complete workflows, and consult
the [API contract](API.md) for exact semantics. The documentation site follows `main`, not the
published gem. CLI, baselines, presets, Rails helper imports and caller-owned exclusions require
1.1 or newer; they are not included in 1.0.0. Check [RubyGems](https://rubygems.org/gems/archunit)
for published versions.

[Projects, selectors and options](#projects) · [Rule recipes](#recipes) · [Test-framework integration](#frameworks) · [Logging and failure reports](#logging) · [Static analysis and Ruby resolution](#analysis) · [Command line (1.1+)](#cli) · [Architecture presets (1.1+)](#presets) · [Example project and dogfooding](#example) · [Development and validation](#development) · [Compatibility and migration](#migration)

<a id="projects"></a>

## Projects, selectors and options

### Explain why a rule exists

Append `.because(...)` to a completed file, layer, slice, or metric rule:

~~~ ruby
rule = ArchUnit.project_files.in_folder('app/api/**')
               .should_not.depend_on_files.in_folder('app/database/**')
               .because('Keep persistence out of the API')

expect(rule).to pass
~~~

The explanation appears once in a failed RSpec, Minitest, or `ArchUnit.assert_passes` assertion.
It is available as `rule.rationale`. Calling `.because(...)` returns a distinct frozen rule;
the original rule and direct `check` results are unchanged. Reasons must be non-blank strings.
Add the explanation after all selectors and modifiers.

### Project Location

The project locator is optional. With no argument, ArchUnitRuby searches from the current directory
for a `Gemfile` or gemspec. Pass a directory or either marker file when analyzing another project:

~~~ ruby
ArchUnit.project_files('/workspace/my_app')
ArchUnit.project_files('/workspace/my_app/Gemfile')
~~~

Source discovery skips symlinked files and directories, including project-local aliases. This
avoids duplicate file identities and unintentionally parsing linked source outside the project.
Direct file-information extraction also checks the canonical source path against the project root.
On POSIX a literal backslash is legal in a name, but cannot be represented as an ArchUnit file
identifier. Rename that project root, or rename or exclude the affected source. Discovery reports
an error rather than silently analyzing a different file.

### Built-in exclusions

Without `exclude_patterns:`, discovery skips folders that hold tools, dependencies or build output
rather than project source:

- at any depth: `.bundle`, `.cache`, `.git`, `.hg`, `.ruby-lsp`, `.svn`, `.yardoc`,
  `node_modules` and Bundler's `vendor/bundle`;
- at the project root only: `build`, `coverage`, `dist`, `log`, `pkg`, `tmp` and `vendor`.

Folders with those names deeper in the tree, such as `app/models/vendor` or `lib/gitlab/ci/build`,
are analysed like any other source folder. Up to 1.2 these names were skipped at any depth; add
`source_exclusions: ['vendor/']` (or a `vendor/` line in `.archignore`) to keep skipping a name
everywhere.

### Project-wide exclusions

Add a `.archignore` at the detected project root to keep generated or intentionally out-of-scope
Ruby files out of dependency graphs and file-based metrics:

~~~ text
# Architecture exclusions (not a full gitignore parser)
/db/migrate/
generated/
**/*_generated.rb
~~~

Blank lines and full-line `#` comments are ignored. Bare names match at any directory depth;
patterns containing `/` are project-relative, and a leading `/` anchors a pattern to the root.
A trailing `/` matches directories and their descendants, not similarly named files. Windows
separators are normalized. Only the root file is read; nested `.archignore` files are not inherited.

These patterns combine with the built-in exclusions or explicit `exclude_patterns:`; `[]` disables
the defaults, not `.archignore`. Effective pattern changes automatically select a fresh cached graph.
Source-code edits still require `clear_cache: true` in a long-lived process. The file is limited to
1 MiB, must be a regular non-symlink file, and is decoded as UTF-8 with invalid bytes replaced.
Negation (`!pattern`), NUL characters, and a bare `/` are rejected with `ArchUnit::UserError`.
No configuration or application code is executed.

For read-only audits, 1.1 also accepts caller-owned exclusions without creating or
editing a target `.archignore`:

~~~ ruby
options = ArchUnit::CheckOptions.new(
  source_exclusions: ['lib/generators/active_record/templates/migration.rb']
)
violations = rule.check(options)
graph = ArchUnit.project_graph.with_check_options(options).to_json
counts = ArchUnit.metrics.count.classes.measure(options)
report_options = ArchUnit::MetricsExportOptions.new(check_options: options)
ArchUnit.metrics.count.export_as_html('metrics.html', report_options)
~~~

~~~ sh
bundle exec archunit check --config /path/to/your/trusted-rules.rb \
  --exclude-source 'lib/generators/active_record/templates/migration.rb' \
  --exclude-source 'lib/generators/active_record/templates/migration_existing.rb'
~~~

`source_exclusions` is an immutable array of project-relative globs. It is **additive** to defaults
and root `.archignore`; it never re-enables repository-excluded files. Only the low-level legacy
`exclude_patterns: []` argument disables defaults, and repository/caller exclusions still apply.
Separators and leading `./` normalize, directory-only patterns retain their meaning, and duplicates
or ordering do not create a different graph-cache entry. Negation, parent traversal, drive/UNC
paths, NUL/newlines, empty patterns and a bare `/` are rejected.

Graphs, source metrics, coupling metrics and reports share this source policy. Fluent selectors
such as `.in_path('app/**')` select rule subjects **after** whole-project discovery; they do not
exclude generator templates from parsing. Included malformed Ruby remains `SourceParseError`
(CLI exit 2); zero selected subjects remain violations. No directory named `templates` is ignored
automatically: exclude only identified non-source files, or fix actual Ruby syntax errors.

### Fluent Grammar

Every rule is built left to right from the same small grammar:

| Stage | Purpose | Examples |
| --- | --- | --- |
| Entry | Choose the architectural vocabulary | `project_files`, `project_layers`, `project_slices`, `project_graph`, `metrics` |
| Scope | Select subjects; repeated scopes use AND | `in_folder`, `in_path`, `with_name`, `for_classes_matching` |
| Mood | Choose the expected direction | `should`, `should_not` |
| Predicate | State the policy | `have_no_cycles`, `depend_on_files`, `adhere_to_diagram` |
| Object | Select the target of a relational rule | `in_folder`, `matching`, a layer or slice name |
| Terminal | Execute or render | `check`, `to_json`, `export_as_html`, `measure` |

Building a rule is lazy and does not scan the filesystem. `check`, `measure`, snapshot/report
terminals, and export terminals perform the work. Builders are immutable, so a scope can be reused:

~~~ ruby
services = ArchUnit.project_files.in_folder('app/services/**')

cycle_rule = services.should.have_no_cycles
database_rule = services.should_not.depend_on_files.in_folder('app/database/**')
~~~

String patterns are anchored globs. `*` stays inside one path segment, `**` crosses directories,
and `?` matches one non-separator character. Most selectors also accept regular expressions;
`defined_by_regex` is the explicit regex form for slices, while `in_file` takes one exact path.
Paths are project-relative and normalized to `/` separators.

A scope matching zero files returns `EmptyTestViolation`; it does not silently pass. Opt out only
when an empty result is genuinely valid:

~~~ ruby
rule.check(ArchUnit::CheckOptions.new(allow_empty_tests: true))
~~~

<a id="recipes"></a>

## Rule recipes

### File Rules

File rules cover cycles, naming, location, internal dependencies, external modules, and custom
source predicates:

~~~ ruby
rules = [
  ArchUnit.project_files.in_path('lib/**/*.rb').should.have_no_cycles,
  ArchUnit.project_files.in_folder('app/services/**')
          .should.have_name('*_service.rb'),
  ArchUnit.project_files.in_folder('app/domain/**')
          .should_not.depend_on_external_modules.matching('faraday')
]

rules.each { |rule| ArchUnit.assert_passes(rule) }
~~~

A custom predicate receives an immutable `FileInfo` with `path`, `name`, `extension`, `directory`,
complete `content`, and non-blank `lines_of_code`:

~~~ ruby
rule = ArchUnit.project_files.in_folder('app/services/**')
               .should.adhere_to(
                 ->(file) { file.lines_of_code < 300 },
                 'services must stay below 300 non-blank lines'
               )
~~~

### Keep write calls out of query files (1.2+)

~~~ruby
rule = ArchUnit.project_files.in_path('app/queries/**')
               .should_not.contain_calls_named(%i[delete_all destroy_all])
expect(rule).to pass
~~~

`store.read` is allowed; `store.delete_all` is reported at the written call site. This also
matches the same spelling on unrelated receivers, and does not infer `send(:delete_all)`.
Use it for a naming policy in a known part of your own code, not as proof of read-only behavior.

### Layer Dependencies

Named layers express an allowlist or blocklist over groups of files:

~~~ ruby
rule = ArchUnit.project_layers
               .layer('api').defined_by('app/api/**/*.rb')
               .layer('services').defined_by('app/services/**/*.rb')
               .layer('database').defined_by('app/database/**/*.rb')
               .where_layer('api').may_only_depend_on_layers('services')
               .where_layer('services').may_only_depend_on_layers('database')
               .where_layer('database').may_only_depend_on_layers

expect(rule).to pass
~~~

Dependencies within one layer are always allowed. Edges with an unassigned endpoint are ignored.
Calling `may_only_depend_on_layers` without targets seals a layer; `may_not_depend_on_layers`
requires at least one forbidden target.

### Architecture Slices and PlantUML

Slices group files by one captured path segment and preserve every concrete dependency as evidence:

~~~ ruby
slices = ArchUnit.project_slices.defined_by('lib/my_app/(**)/')
rule = slices.should_not.contain_dependency('api', 'database')

expect(rule).to pass
~~~

`(**)` is the slice capture. `defined_by_regex` uses the first regular-expression capture instead.

A checked-in PlantUML component diagram can also be the architecture contract:

~~~ ruby
rule = slices.should
             .ignoring_external_slices
             .adhere_to_diagram_in_file('docs/architecture.puml')

expect(rule).to pass
~~~

The supported subset recognizes components, directed dependencies, comments, and `@startuml` /
`@enduml`. Use `to_plantuml` or `export_as_plantuml(path)` to generate a diagram from the real graph.

### Dependency Graph Reports

Graph reporting builds one immutable snapshot and renders it consistently as DOT, Mermaid, D2, CSV,
JSON, or self-contained HTML:

~~~ ruby
report = ArchUnit.project_graph
                 .include_external_dependencies
                 .focus_on('app/services/**', 2)
                 .collapse_to_folder_depth(2)
                 .titled('Service dependencies')

puts report.summary.node_count
report.export_as_html('reports/services.html')
~~~

Queries include `focus_on`, `reachable_from`, and `dependents_of`. Collapse by folder depth or a
regular-expression replacement. Every format has an in-memory `to_<format>` and an
`export_as_<format>(path)` terminal. External imports are leaves: a query never follows an import
into an unrelated project file just because their names match. If two displayed labels collide,
the external label gets a ` [external]` suffix (repeated if needed). Filters use the original names.

### Code Metrics

Metric scopes select files and Ruby classes before measurement or assertion:

~~~ ruby
services = ArchUnit.metrics
                   .in_path('app/services/**/*.rb')
                   .for_classes_matching('*Service')

size_rule = services.count.method_count.should_be_below_or_equal(20)
cohesion_rule = services.lcom.lcom4.should_be(1)
distance_rule = services.distance.instability.should_be_below(0.8)

[size_rule, cohesion_rule, distance_rule].each { |rule| ArchUnit.assert_passes(rule) }
~~~

Count metrics cover class methods and fields plus file lines, statements, imports, classes, and
top-level functions. Cohesion includes LCOM96a, LCOM96b, LCOM1-5, and LCOM*. Dependency-derived
metrics include abstractness, instability, main-sequence distance, coupling factor, and normalized
distance. Zone guards detect the conventional zones of pain and uselessness.

Use `measure` for immutable numeric results, `custom_metric` for a calculation over `ClassInfo`, and
`export_as_html` for an offline metrics report:

~~~ ruby
services.count.export_as_html('reports/service-counts')
~~~

The threshold vocabulary is intentionally limited to `should_be_below`, `should_be_above`,
`should_be`, `should_be_below_or_equal`, `should_be_above_or_equal`, and `should_satisfy`.

### Pattern Exclusions

Every selector accepts `except:` in the same call. A plain pattern or array uses the parent
selector's context, including filenames for path and folder selectors:

~~~ ruby
scope = ArchUnit.project_files.in_path(
  'app/**/*.rb',
  except: ['app/generated/**', 'schema.rb']
)
~~~

Use explicit targets when needed. Supported keys are `in_path`, `in_folder`, `with_name`, and
`for_classes_matching`:

~~~ ruby
scope = ArchUnit.metrics.in_path(
  'app/**/*.rb',
  except: { in_folder: 'app/generated', with_name: '*_spec.rb' }
)
~~~

<a id="frameworks"></a>

## Test-framework integration

### Results and Test Frameworks

`check` returns an array of structured violations. Architecture disagreement is data, not an
exception:

~~~ ruby
violations = rule.check
violations.each { |violation| puts violation.class }
~~~

Translate that result into a test failure at the boundary that suits your suite:

~~~ ruby
expect(rule).to pass              # RSpec
assert_passes(rule)               # Minitest test case
ArchUnit.assert_passes(rule)      # Framework-neutral
~~~

`ArchUnit.format_violations` and `ResultFactory` provide stable human-readable output. All
violations retain the concrete dependency, file, layer, slice, or metric evidence that caused them.

<a id="logging"></a>

## Logging and failure reports

Logging is off by default and belongs to one check; there is no process-global configuration:

~~~ ruby
logging = ArchUnit::LoggingOptions.new(
  level: :debug,
  output_directory: 'tmp/archunit-logs',
  append: false
)

violations = rule.check(ArchUnit::CheckOptions.new(logging: logging))
~~~

Levels are `debug`, `info`, `warn`, and `error`. The fixed events cover check start/end, progress,
violations, and metric evidence. `io:` defaults to `$stderr`, accepts any writable stream, and may be
`nil`. File output creates missing directories and writes timestamped `archunit-*.log` files.

At `:debug`, inspection includes the project root, each discovered file, every dependency with
its import kind and external flag, selected files, and all metric calculations (including passing
values). It observes the same graph on both cold and cached checks. Custom metrics run once.
Check options and returned violations retain their existing behavior.

| Level | Included output |
| --- | --- |
| `:debug` | Graph inspection, selections, metric values, and everything below |
| `:info` | Check lifecycle and progress, violations, technical errors |
| `:warn` | Violations and technical errors |
| `:error` | Technical errors |

Example debug lines (timestamp prefixes omitted):

~~~ text
[DEBUG] inspect: discovered file: "lib/service.rb"
[DEBUG] inspect: dependency: "lib/service.rb" -> "json" (external=true, kinds=[:require])
[DEBUG] inspect: selected file: "lib/service.rb"
[DEBUG] log metric: method_count=3 [lib/service.rb:Service]
~~~

For file-only CI artifacts, use `io: nil` with `output_directory:` and archive that directory.
Logging sink errors still propagate. Debug details are produced lazily; checks with logging
disabled create no output or log files.

### Readable, colored failure reports

The same formatted, numbered reports work with RSpec, Minitest, or standalone checks:

~~~ ruby
puts ArchUnit.format_violations(violations)               # Detect terminal support
puts ArchUnit.format_violations(violations, color: true)  # Force ANSI colors
puts ArchUnit.format_violations(violations, color: false) # Plain CI/file output
~~~

Failure headings are bold red, violation headings yellow, and successful results green. Reports
include dependency, file, or metric evidence. Automatic color detection respects `NO_COLOR`,
`TERM=dumb`, and non-terminal output. Log files remain plain text for searching and CI artifacts.

<a id="analysis"></a>

## Static analysis and Ruby resolution

### What ArchUnitRuby Extracts

ArchUnitRuby uses Prism and statically recognizes:

| Ruby source form | Import kind |
| --- | --- |
| `require 'json'` | `:require` |
| `require_relative '../models/order'` | `:require_relative` |
| `autoload :Order, 'models/order'` | `:autoload` |
| `load 'config/setup.rb'` | `:load` |
| `load 'config/setup.rb', true` | `:load` |
| `require_dependency 'item'` (explicit Rails opt-in) | `:require_dependency` |

`load` also accepts its optional wrap argument with implicit, `Kernel`, or `::Kernel` receivers.
The path must still be a literal or safely known local string. Effectful wrap expressions or
explicit `&` block conversions invalidate tracked local paths; splatted/forwarded arguments stay
unresolved rather than inventing a dependency. The analyzer never executes the load or wrap code.

Project dependencies use normalized, project-relative paths. Standard-library and gem dependencies
retain the module name written in source. Inline or immediately preceding ignore directives can
suppress known compatibility imports:

~~~ ruby
require 'legacy/client' # archunit: ignore legacy/client

# archunit: ignore experimental/plugin
require 'experimental/plugin'
~~~

Preceding local assignments to literal strings are also recognized for all four import forms:

~~~ ruby
path = '../retrieval/store'
require_relative path
~~~

Inference follows assignment order within straight-line lexical scopes. Reassignment replaces the
value; aliases, mutation, unknown calls receiving the value, reflection, and unsupported control
flow invalidate it. Values are not carried across branches, loops, exception handlers, or captured
blocks. Once a closure or reflective binding can access an enclosing scope, local inference remains
disabled for that scope. Independent literal assignments inside a method or block can still resolve. Runtime values
such as `ENV.fetch('PLUGIN_PATH')`, interpolation, and method results remain unresolved. No source,
Gemfile, gemspec, initializer, or `const_missing` hook is executed.

A bounded AST whitelist also recognizes file-relative construction, including the pattern used by
RestClient:

~~~ ruby
require File.dirname(__FILE__) + '/restclient/version'
require File.expand_path('../db/store', __dir__)
path = __dir__ + '/../db/store.rb'
load path, true
~~~

Supported operands are string literals, `__FILE__`, zero-argument implicit `__dir__`, and nested
whitelisted expressions. String `+` concatenates two such operands. `File`/`::File.dirname` accepts
one absolute operand; `File`/`::File.expand_path` accepts an absolute operand or a path with an
explicit absolute base. CWD/drive-relative expansion, `~` expansion, interpolation, `File.join`,
`Pathname`, local variables *inside* these expressions, and arbitrary methods remain unresolved.
An entire computed result can be assigned to a local and used under the same safety rules above.
Folding is bounded to 12 nested levels and 16 KiB strings.

These intrinsics assume ordinary Ruby core semantics. Source-local `File`/`String` shadowing or
reopening, `__dir__` overrides, refinements, and reflective mutation disable the affected inference
conservatively across that source file. Arbitrary cross-file core monkey-patches are not modeled.
Existing exclusions, canonical target matching and symlink boundaries still apply. See Ruby's
[path expansion](https://docs.ruby-lang.org/en/3.3/File.html#method-c-expand_path) and
[`__dir__`](https://docs.ruby-lang.org/en/3.3/Kernel.html#method-i-__dir__) semantics.

### Rails Helper Imports (Opt-in, 1.1+)

File-relative expression folding above and the Rails helper option below require 1.1 or newer;
1.0.0 retains its literal/local-literal import contract.

Enable static `require_dependency` recognition only for code where that name has Rails semantics:

~~~ ruby
options = ArchUnit::CheckOptions.new(
  rails_imports: true,
  load_paths: ['app/models', 'app/services'],
  dependency_analysis: :imports_and_constants # optional; imports mode also works
)
rule = ArchUnit.project_files.in_path('app/controllers/**')
               .should_not.depend_on_files.in_path('app/models/**')
ArchUnit.assert_passes(rule, options)
~~~

The default is `rails_imports: false`. Under the opt-in, implicit and `self.require_dependency`
calls with supported literal/local/static paths produce `:require_dependency` edges. Explicit
custom receivers are not assumed to be Rails. Source-local helper overrides or reflection make
accepted calls unresolved instead of inventing targets; cross-file method replacement is not
modeled. Dynamic `Rails.root`/glob paths, forwarded arguments and unknown local values increment
the unresolved-import counter. Counters describe static call sites, not runtime loop iterations.

Explicit `load_paths` are validated project-local directories and are searched first, in supplied
order, for the helper; ordinary `require` keeps its existing search order. The opt-in does not
discover Rails autoload paths or boot Rails. Missing helper targets retain the existing external
dependency representation. Exclusions, source evidence, rule/report integration and cache identity
use the same pipeline in both analysis modes.

~~~ sh
bundle exec archunit check --rails-imports --load-path app/models --load-path app/services
~~~

CLI JSON includes additive `rails_imports` and `load_paths` settings; `--no-rails-imports` disables
the helper explicitly. Rails itself documents
[`require_dependency` as obsolete for modern autoloading](https://api.rubyonrails.org/classes/ActiveSupport/Dependencies/RequireDependency.html).
This compatibility option models existing legacy/engine code, not complete Rails runtime behavior.

<a id="rails-associations"></a>

### Rails association class names (1.2+, opt-in)

An association names a model in a string or by Rails' naming convention, with no import or
ordinary constant reference:

~~~ruby
class Order < ApplicationRecord
  belongs_to :store, class_name: '::Storage::Store'
  has_many :payments # Payment
end
~~~

Use `ArchUnit::CheckOptions.new(rails_associations: true)` or
`bundle exec archunit check --rails-associations`. The option is separate from both
`rails_imports` and `dependency_analysis`. It uses the same included-source declaration index
as expanded mode, so it adds cold analysis work even if ordinary constant reads remain off.

The supported sites are bare or `self.` calls in a named class body, directly or inside a
`with_options` block without block parameters, when the class's project-declared superclass chain
reaches `ApplicationRecord` or `ActiveRecord::Base` (optionally root-qualified), so an STI subclass
such as `class Admin < User` counts when `User < ApplicationRecord`.
Supported macros are `belongs_to`, `has_one`, `has_many` and `has_and_belongs_to_many`.
Use a symbol association name, an optional literal lambda scope and literal keyword options. A
literal quoted string or symbol `class_name:` names the class. Without one, the class is derived
from the association name as Rails does, with ActiveSupport's default English inflections:
`has_many :people` means `Person` and `belongs_to :billing_account` means `BillingAccount`. The
app's own inflection rules are not read; an inferred name also matches the one declared class that
differs from it only in case or underscores, which covers acronyms such as `OAuthToken`. Literal
`with_options` keywords merge into the calls inside, as in Rails. Names use ASCII constant path
segments. A string hash key such as `"class_name" => ...` is not a Rails symbol option. Dynamic
values, keyword splats, duplicate keys, polymorphic targets, `as:` and `through:` are unresolved.
Indirect calls, custom macros, concerns (`included do`) and alternate receivers are outside the
scanned sites.

With a leading `::`, lookup starts at root. Otherwise, names are tried under the model's full
name, then enclosing namespaces, then root (with Rails' root-first exception when the supplied
name equals the model's basename). This is a bounded approximation of [Active Record lookup](https://github.com/rails/rails/blob/v8.1.0/activerecord/lib/active_record/inheritance.rb#L242-L269):
the first known candidate must have a class declaration in one included file. Ambiguous and
non-class candidates are not guessed past. No Rails boot, autoload mapping, runtime aliases,
overridden macro behavior, or custom inflection rules are evaluated.

The CLI reports `rails_association_sites`, `unresolved_rails_associations`, and
`ambiguous_rails_associations` in enabled analysis scopes. They count only the supported call
sites encountered and do not measure semantic coverage. An import and an association can share a
file edge and retain separate evidence. Legacy checks and baselines are unchanged when disabled.

### Constant References

`dependency_analysis: :auto`, the default, enables constant references for Rails and Zeitwerk
projects. For other autoloaded applications, enable dependencies from known project constants
alongside imports explicitly:

~~~ ruby
options = ArchUnit::CheckOptions.new(dependency_analysis: :imports_and_constants)

# Detects Retrieval::Store.new even without require_relative.
rule = ArchUnit.project_files
               .in_path('app/api/**')
               .should_not.depend_on_files.in_path('app/retrieval/**')
violations = rule.check(options)

report = ArchUnit.project_graph.with_check_options(options)
puts report.to_json
puts ArchUnit.project_slices.defined_by('app/(**)/').to_plantuml(options)
values = ArchUnit.metrics.distance.instability.measure(options)
~~~

`:auto` resolves once per project root, when the graph is built: `:imports_and_constants` if the
root has `config/application.rb`, or if its `Gemfile.lock` or `gems.locked` lists `rails`, `railties`
or `zeitwerk` among its DEPENDENCIES or as a requirement of one of its PATH gems (a gemspec's runtime
dependencies); `:imports` otherwise. Only paths and lockfile text are read; nothing is loaded. A gem
that merely depends on another gem that uses Zeitwerk keeps `:imports`. Up to 1.2.0 the default was
always `:imports`, so Rails rules passed without seeing most dependencies: a green imports-only check
may simply mean the dependency was not represented in the import graph. Pass `:imports` to keep
cold checks focused on explicit imports, or `:imports_and_constants` for another autoloaded project.
`rails_imports: true` is a separate setting for legacy `require_dependency` calls, not a substitute
for constant analysis, and `rails_associations: true` stays opt-in.

The CLI resolves `--dependency-analysis auto` (the default) for its project root and reports the
mode it used. `archunit check --baseline FILE` without `--dependency-analysis` keeps the mode the
baseline's entries were recorded with, so baselines written by 1.2.0 and earlier keep matching; a
baseline without entries uses the automatic choice. Regenerate a baseline with
`archunit baseline --output FILE --force` to record it with constant analysis.

Expanded mode indexes declarations from the same included source files, then resolves references
to definition files. This adds cold-check time and memory, especially in larger projects; later
checks with the same extraction options can reuse the cached graph. Measure on your own code and
verify a known violating reference before enabling a rule in CI. Files remain graph nodes.
It supports lexical nesting, compact namespaces, root-qualified names, and explicit superclass,
`include`, `prepend`, and `extend` references. Nested `module A; module B` includes `A` in lexical
lookup; top-level `module A::B` does not. A nearer namespace shadows a root namespace even when its
requested child is missing.

Ordinary `=` and conditional `||=` constant declarations are indexed, including qualified and
root-qualified forms. A conditional declaration records a possible definition file, not proof that
the assignment executes or its resulting value. Several candidate files are settled by the owner
rules below or stay ambiguous. Other
compound writes (`&&=`, operators) and multiple-assignment declarations are not inferred as new
definition owners; unsupported targets remain unresolved rather than inventing ownership.

Qualified class/module declarations and `=`/`||=` writes also read their namespace receiver:
`class Db::Service` and `Db::VALUE = 42` depend on the unique file defining `Db`, not on a prior
definition of `Service` or `VALUE`. Root qualification and enclosing lexical lookup are preserved;
unknown namespace owners, and reopened ones the owner rules below cannot settle, remain unresolved
or ambiguous.

Unqualified names follow Ruby's lookup order: the lexical scopes, then the superclasses and the
`include`d, `prepend`ed or `extend`ed modules that the project declares, then the top level. So
`class Order < ApplicationRecord` can depend on `PaymentService`, and `class Request < Base`
resolves `TOKEN` to `Base::TOKEN` before a top-level `TOKEN`. A `class << self` body is a scope of
its own: like Ruby, it searches the `extend`ed modules but not the superclass's constants. Blocks
such as a concern's `included do` keep the scope they are written in. Ancestors defined outside the
project (Rails base classes, gems) are not read, so a constant only they supply falls through to the
top level, as in packwerk. `const_set` and `autoload` with a literal name declare that constant; a
`const_set` whose name cannot be read stops the top-level fallback in that namespace, because it
could shadow any name there.

When a constant is declared in several files, its owner is chosen the way Zeitwerk loads it. The
file whose path names the constant below an autoload root wins: `app/models/user.rb` owns `User`
although `app/models/user/preferences.rb` reopens it. Roots are recognized by shape at any depth (a
`lib` directory, `app/<kind>` and `app/<kind>/concerns`, so packs and engines count), and names
compare without case or underscores, so `activitypub/` matches `ActivityPub`. A constant declared
inside a named file's namespace, such as `Discourse::InvalidAccess` in `lib/discourse.rb`, belongs
to that file. Otherwise the only file whose declaration does more than nest classes, modules or
constants owns it: `module Jobs` with methods in `app/jobs/base.rb` owns `Jobs` against every
`module Jobs; class Notify ...; end; end`. Files in `spec`/`test` folders and `*_spec.rb` or
`*_test.rb` files never take ownership from production code.

Constants of Ruby and its default libraries, and the top-level constants of the gems in the
project's `Gemfile.lock` or `gems.locked` (GEM and GIT sources; PATH gems count as project code),
belong to Ruby and those gems. A project file that reopens one, such as `String` in
`lib/core_ext/string_ext.rb` or `ActiveRecord::Base` in an initializer, extends it without owning
it, so using `String` is not a dependency on that file. A file named for such a constant, such as
`lib/active_record/batch_touching.rb` for `ActiveRecord::BatchTouching`, still owns it. The lockfile
is read as text, never evaluated.

References whose owner these rules cannot settle (ambiguous), missing definitions, and dynamic
definitions are omitted, never assigned to an arbitrary file. `Alias = Original` defines
`Alias` in its own file and records the reference to `Original`; lookup through aliases such as
`Alias::Child` is not followed. Use explicit `::Namespace::Constant` references or import rules
where those limits matter. Static analysis does not establish runtime load order
or whether a conditional use executes. Qualified declaration owners are stabilized before lookup;
if they do not stabilize within eight index passes, the project contributes imports only and its
constant uses are counted as unresolved.

In expanded mode, an import and a constant use between the same files produce one logical edge.
Its `import_kinds`
includes `:constant_reference`; `edge.evidence` and JSON graph exports retain the referenced name,
source span, and definition line for constant uses. Import evidence retains its call span. CSV,
HTML, and diagram reports use the same merged graph; CSV/HTML distinguish dependency kinds.
`# archunit: ignore` continues to suppress imports only, not constant references. Import-only mode
leaves `edge.evidence` empty for compatibility with existing edge-value comparisons;
`ArchUnit::Extraction.extract_imports` retains call locations in both modes.

For diagnostics, pass an `ArchUnit::Extraction::ExtractionProfile` to
`ArchUnit::Extraction.extract_graph(root, options: options, profile: profile)`. Its counters include
`unresolved_imports`, `unresolved_constant_references`, and `ambiguous_constant_references`; unknown
third-party constants do not become architecture violations. These counts describe a cold analysis;
a cache hit does not rerun diagnostics. Included malformed Ruby now raises
`ArchUnit::SourceParseError < ArchUnit::TechnicalError` in both modes and in AST metrics, rather
than silently returning a partial graph or zero counts. Its immutable `diagnostics` contain
`path`, one-based `line` and `column`, and the parser `message`; the extraction profile increments
`malformed_files`. Fix or explicitly exclude invalid files using the project source policy.
Fluent rule selectors do not limit graph discovery. Failed graph builds are not cached; after
editing previously cached valid source, the normal explicit `clear_cache: true` policy still applies.
This intentionally changes the 0.0.1 prototype's permissive behavior in the 1.0 API.

Expanded analysis uses a bounded Prism index and adds no runtime dependency. The design spike
considered [RubyDEX](https://github.com/Shopify/rubydex), whose semantic index is broader but adds a
Rust/native extension and platform packaging requirements. Reusing our existing Prism parser keeps
the Ruby 3.3/3.4/4.0 Windows/Linux support contract; each included source is parsed once per graph
build. A later semantic backend can broaden the documented lookup subset. Lookup fixtures follow
the [Ruby constant-scope documentation](https://docs.ruby-lang.org/en/master/syntax/modules_and_classes_rdoc.html#label-Constants).

Repositories containing multiple gems are discovered statically: every `*.gemspec` beneath the
project root contributes its adjacent existing `lib` directory to feature resolution. Gemspecs are
never evaluated. Add non-standard source roots explicitly through the per-check options bag; paths
are relative to the project root, must remain inside it, and use the order given after the normal
top-level `lib` and project-root search locations:

~~~ ruby
options = ArchUnit::CheckOptions.new(
  load_paths: ['components/billing/source', 'plugins/search/lib']
)

violations = rule.check(options)
report = ArchUnit.project_graph.with_check_options(options)
~~~

Load-path choices and dependency-analysis mode affect graph caching. Equivalent normalized choices
reuse a cached graph, while a different mode or load-path set builds a separate graph. Use
`clear_cache: true` after changing files, constant definitions, or gemspec
layout within one process.

<a id="cli"></a>

## Command line (1.1+)

ArchUnitRuby 1.1 adds an `archunit` executable; 1.0.0 does not include it. Run it through Bundler
to use the version selected by your project's lockfile:

~~~sh
bundle exec archunit init
# Review and customize .archunit.rb before running checks.
bundle exec archunit check
bundle exec archunit check --format json --dependency-analysis imports_and_constants
bundle exec archunit explain
~~~

The starter checks cycles in `lib/**/*.rb`. Replace or extend it with named rules, for example:

~~~ruby
# .archunit.rb -- trusted executable Ruby
rule 'API stays out of storage' do
  project_files.in_path('app/api/**').should_not.depend_on_files.in_path('app/db/**')
    .because('Keep storage private')
end
~~~

Configuration helpers `project_files` / `files`, `project_layers` / `layers`, `project_slices`, and
`metrics` default to `--project DIRECTORY` (the working directory otherwise). `--config FILE` selects
a configuration relative to the invocation directory; the default is `PROJECT/.archunit.rb`.
`init` refuses to overwrite an existing destination, including directories and dangling symlinks.

`check` returns exit **0** when every rule passes, **1** for architecture violations (including empty
selections), and **2** for argument, configuration, or analysis errors. Text uses the existing
violation wording. `--format json` returns a schema-versioned document with per-rule names, rationales,
violations, summary counts, and structured parse diagnostics for malformed source. `explain` lists
configured rules and settings without checking them: `configured` / `not_checked` is not a passing
architecture result. It is not yet a semantic dependency trace or focused-path report.

CLI diagnostics (1.1+) include an additive schema-1 `analysis` section and per-rule
scope IDs. Each scope reports its project root, effective source exclusions, actual analysis
mode, source-file count, unresolved imports/constants, and ambiguous constant references.
Repeated rules sharing a cached graph share its original counts; different roots, policies,
modes, or refreshed graphs have separate scopes. Counts are not summed across overlapping scopes.
`null` in JSON / `unavailable` in text means that analysis was not performed or did not finish,
not a measured zero. Metric-only rules report source counts but no dependency-analysis counts;
`explain` does not claim to have analyzed sources.

These counters describe observations, **not a semantic-coverage percentage or proven missing
dependencies**. Unresolved imports count unsupported/dynamic import expressions, not every literal
external gem import. Unresolved constants can include external symbols and unsupported lookup;
ambiguity includes constants reopened across files. Unknowns remain nonfatal, while included
syntax errors still exit 2. Passing a rule means no violations in the statically resolved graph,
not proof of complete runtime architecture.

Only run configurations you trust: `.archunit.rb` is arbitrary executable Ruby, **not a sandbox**,
and `explain` also loads it. For an untrusted target repository, provide your own trusted
configuration via `--config`. The CLI does not automatically load target application source,
evaluate a target Gemfile/gemspec, install its dependencies, or boot Rails. Invoking Bundler yourself
still has Bundler's normal Gemfile behavior. RSpec/Minitest remain fully supported; the CLI composes
the same Checkable rules and is not a replacement for their integrations.

#### Gradual adoption with explicit accepted debt (1.1+)

```sh
# Evaluate all rules and explicitly record current supported violations; review this JSON in Git.
bundle exec archunit baseline --output .archunit-baseline.json
bundle exec archunit check --baseline .archunit-baseline.json
```

Every rule still runs over the same sources. The baseline accepts specific violations, not whole
files. New violations **and stale entries for fixed/removed violations** fail with exit 1; invalid
baseline/config/source errors exit 2. A fully accepted result exits 0 with status `accepted`, not a
clean `passed` result. Raw violations stay visible, with separate accepted/new/stale counts.
`check` never rewrites debt. Explicitly regenerate with `baseline --output ... --force` only after
reviewing changes; recording debt is not proof that the architecture passes.

Versioned fingerprints use rule names, structured violation data and analysis scope/settings, not
message prose, line numbers or absolute checkout paths. Line edits/relocation preserve identities;
changed rule names, policies or analysis modes can invalidate them. Duplicate occurrences match
one-for-one. Supported identities: built-in file/external dependencies, naming, simple directed
cycles, layer/slice dependencies and numeric metric thresholds. Empty-selection failures, custom
predicates/violations, metric zones and unknown types cannot be recorded silently. Baselines are
bounded JSON (2 MB / 10,000 entries), not executable configuration; symlinks and directories are
rejected. Creation requires a `.json` output and refuses overwrite unless `--force` is explicit.
Atomic output needs a filesystem supporting same-directory hard links; an unsupported filesystem
fails with exit 2, never falls back to overwriting. This is not a sandbox against concurrent hostile
filesystem changes. Review baseline diffs in CI as carefully as rule changes.

<a id="presets"></a>

## Architecture presets (1.1+)

Presets compose the existing named-layer rules, preserving CheckOptions, empty-selection failures,
RSpec/Minitest, CLI, and static-analysis limitations. Construction is lazy; no Rails app is booted.

~~~ruby
rule = ArchUnit.architecture_preset(
  :hexagonal,
  ArchUnit::PresetOptions.new(project_locator: '.', folders: { domain: 'lib/domain/**' })
).because('Keep the domain independent of infrastructure')
expect(rule).to pass
~~~

| Preset | Default layers / source patterns | Allowed cross-layer directions |
| --- | --- | --- |
| `:layered` | presentation `app/api/**`; application `app/services/**`; persistence `app/db/**` | presentation → application → persistence; no skipping |
| `:hexagonal` | domain `app/domain/**`; application `app/application/**`; adapters `app/adapters/**` | application → domain; adapters → application/domain |
| `:rails` | controllers `app/controllers/**`; services `app/services/**`; models `app/models/**` | controllers → services/models; services → models |

Dependencies within a layer are allowed; the innermost layer may not depend on another mapped layer.
Unmapped files and external modules are not constrained by this folder policy; source discovery is
not narrowed. Add file/layer/cycle rules for additional boundaries. Missing policy layers fail by
default; override patterns or consciously use `CheckOptions.new(allow_empty_tests: true)` if intended.
Overlapping observed membership raises UserError instead of choosing a layer silently. All source
patterns can be overridden with `PresetOptions.folders` (String or Array of source globs per layer).
Unknown/duplicate keys and empty patterns are errors. For arbitrary policies use `project_layers`.
The Rails preset is opinionated and expects a services layer; it is not full Rails/DDD verification
and does not enable `rails_imports` or Rails association analysis. Constant analysis comes from the
default `dependency_analysis: :auto` in a Rails app; for an autoloaded project that `:auto` does not
recognize, pass expanded analysis at check time:

~~~ruby
rule = ArchUnit.architecture_preset(:rails)
options = ArchUnit::CheckOptions.new(dependency_analysis: :imports_and_constants)
ArchUnit.assert_passes(rule, options)
~~~

For a CLI-configured preset use `bundle exec archunit check --dependency-analysis imports_and_constants`.
Neither option boots Rails or reproduces its runtime autoloading.

As of 1.2, a passing imports-only Rails preset (now only with an explicit `imports` mode) gets a
CLI hint if all its layers contain files but no cross-file import connects any two selected files.
A genuinely independent set of files can also trigger the hint. It is not a violation or a count
of missed references, and it does not change the exit code. Plain Ruby, RSpec and Minitest checks
stay silent.

The [pinned Discourse canary](https://github.com/dragonsec-ai/ArchUnitRuby/blob/main/scripts/check_rails_zeitwerk_canary.rb)
checks real controller, service, and model files from a Rails app without booting it. In a
disposable copy, a model-to-controller constant reference fails expanded analysis. Imports-only
still passes; adding one unrelated, allowed import removes even its advisory. Use
`imports_and_constants` in Rails CI for this policy, and verify it against a known violation.

In trusted CLI configuration use `rule('Core independent') { architecture_preset(:hexagonal) }`;
the helper defaults to the CLI's selected project root. Public `ArchUnit.architecture_preset` uses
normal project auto-discovery when no locator is supplied.

<a id="example"></a>

## Example project and dogfooding

The [ArchUnitRuby RAG test repository](https://github.com/TristanKruse/ArchUnitRuby-TestRepo-RAG)
is a small layered retrieval-augmented-generation application with two deliberate architecture
violations. Its test suite exercises the public APIs above against real Ruby source on Linux and
Windows.

ArchUnitRuby also dogfoods itself in `spec/architecture_spec.rb`: `common` is isolated, domain
modules cannot depend on one another, implementation files cannot depend on the public surface, and
the complete library graph must remain cycle-free.

<a id="development"></a>

## Development and validation

Start with [CONTRIBUTING.md](CONTRIBUTING.md) for the complete development and pull-request guide.

~~~ bash
git clone https://github.com/dragonsec-ai/ArchUnitRuby.git
cd ArchUnitRuby
bundle install
bundle exec rake
bundle exec rake docs
gem build archunit.gemspec --strict
~~~

`bundle exec rake` validates release metadata, then runs the randomized RSpec suite and RuboCop.
CI additionally enforces 98% line
and 90% branch coverage, runs the dogfooding rules explicitly, builds the documentation, loads the
public API with Ruby warnings, tests optional RSpec/Minitest integrations, builds and installs the
gem artifact, runs the external RAG fixture, and checks Ruby 3.3, 3.4, and 4.0 across Ubuntu and
Windows.

Cold and warm extraction can be profiled independently with a generated multi-gem corpus. The
benchmark reports stage timings, resolution-cache effectiveness, Ruby heap growth, and peak RSS on
platforms that expose it:

~~~ bash
bundle exec ruby benchmark/extraction.rb
~~~

See the [benchmark guide](https://github.com/dragonsec-ai/ArchUnitRuby/blob/main/benchmark/README.md)
for corpus controls, JSON output, and CI limits.

The separate [real-world canary](https://github.com/dragonsec-ai/ArchUnitRuby/blob/main/benchmark/canary/README.md)
checks pinned Rack, Rake, RSpec, and RestClient production-library sources in both dependency modes, including
passing and deliberately failing rules, graph baselines, and cold/warm performance. It never runs
those projects or installs their dependencies, and is not scheduled automatically yet.

The implementation conventions and intended dependency directions live in [`AGENTS.md`](AGENTS.md).

<a id="migration"></a>

## Compatibility and migration

The documented entry points, fluent rule methods, options, public data/error types, and report
formats in the [API guide](https://dragonsec-ai.github.io/ArchUnitRuby/file.API.html) form the 1.x
compatibility baseline. Additive capabilities may be introduced in minor versions; incompatible
public API changes require a new major version and migration notes. Private implementation helpers
are not part of that contract. Correctness fixes can reveal violations that earlier versions missed;
review the changelog when updating.

When upgrading from 0.0.1:

- The default remains import-only. Explicitly opt into `dependency_analysis: :imports_and_constants`
  when you want the documented static constant-reference model; it may reveal additional violations.
- Included malformed Ruby now raises `SourceParseError < TechnicalError`, rather than silently
  passing or returning zero AST counts. Fix or explicitly exclude invalid source files.
- Project `.archignore` exclusions and skipped symlinked source entries can change the discovered
  file set. Empty selections are still violations by default; check selectors rather than blindly
  allowing empty tests.
- Cached graph results still require explicit clearing after source edits in a long-lived process.

Stable API compatibility does not mean complete Ruby interpretation or exhaustive runtime detection.
The supported static-analysis boundaries below remain part of the contract.

<a id="limits"></a>

## Boundaries and further research

File dependencies remain the primary vocabulary. Dynamic import paths, unsupported/inherited lookup,
ambiguous declarations and runtime metaprogramming cannot be resolved completely. Neither a passing
rule nor an uncertainty count proves complete runtime architecture. Full method-call/signature
protocols and semantic component selectors are not shipped; the
[bounded evaluation](https://github.com/dragonsec-ai/ArchUnitRuby/blob/main/design/semantic-boundaries.md)
records the decision and probes. Graph queries are available, but semantic CLI tracing is not claimed.

PlantUML support is a small component-diagram subset. `.archignore` does not support negation or
nested ignore files.

File cycle rules report the shortest cycle through each file that is on a cycle, each cycle once
(`cycle_reporting: :shortest`; up to 1.2.0 the default was `:exhaustive`). Every file on a cycle
appears in at least one reported cycle, and the work stays proportional to files times
dependencies. Dense graphs can have exponentially many elementary cycles: on Mastodon's and
Discourse's `app/**/*.rb` with constant analysis, listing all of them did not finish within 90 and
120 seconds (about 1 and 4 GB), while the shortest cycles take a fraction of a second. Pass
`cycle_reporting: :exhaustive` (`--cycle-reporting exhaustive`) for every elementary cycle, or
`:witness` for one cycle per cyclic group. The whole selected graph is checked in every mode; a
shorter report cannot turn a cycle into a pass. Self-edges, external imports and dependencies
outside the file selection are treated alike in all modes.

The CLI keeps exhaustive reporting for `baseline` and `check --baseline` unless you pass
`--cycle-reporting`, because baselines from 1.2.0 and earlier list every cycle path and the paths
shortest mode does not report would count as stale. Each shortest cycle is also an elementary
cycle, so an exhaustive baseline still accepts it. To move a baseline to shortest mode, regenerate
it with `archunit baseline --output FILE --cycle-reporting shortest --force` and check with the
same flag.

No-target-execution is not an OS sandbox against a hostile, concurrently changing filesystem.

For reproducible Linux/Windows timing, startup, memory and changed-source evidence, see the
[representative performance study](https://github.com/dragonsec-ai/ArchUnitRuby/blob/main/benchmark/study/README.md).
Its generated shared-policy shapes and pinned sparse Discourse profile do not establish universal
speed or semantic parity. The study bundle is separate from the gem's runtime dependencies.

[Support](SUPPORT.md) · [Security](SECURITY.md) · [Contributing](CONTRIBUTING.md)
