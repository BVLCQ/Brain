# Style

We aim to write code that is a pleasure to read, and we have a lot of opinions about how to do it well. Writing great
code is an essential part of how we work, and we set a high bar for every change. We care about how code reads, how
it looks, and how it makes you feel when you read it.

These rules are Fizzy's ([`STYLE.md`](https://github.com/basecamp/fizzy/blob/main/STYLE.md)), adapted to Brain. Brain
starts with no code that contradicts them, so they apply as written. When you write new code, find similar code in
this repository or in the reference apps ([`docs/engineering/sota.md`](docs/engineering/sota.md)) and match it.

## Vanilla Rails is plenty

We favour a [vanilla Rails](https://dev.37signals.com/vanilla-rails-is-plenty/) approach: thin controllers calling a
rich domain model. Brain has no service-object layer and no reflex to extract everything into interactors.

Controllers parse params, check presence and the gate, call the model, and render. Calling plain Active Record
operations is fine:

```ruby
class Tasks::NotesController < ApplicationController
  def create
    @note = @task.notes.create!(note_params)
  end
end
```

For more complex behaviour, prefer clear, intention-revealing model APIs that controllers call directly:

```ruby
class Tasks::ClosuresController < ApplicationController
  def create
    @task.close(how: params[:how], evidence: @evidence)
  end
end
```

A plain Ruby object or form object is fine when it is justified (the focus planner, the Brain 2 importer). Don't
treat it as a special artifact:

```ruby
Focus::Planner.new(week: Week.current).plan
```

Before extracting an abstraction, count the real places that use it. **Three verified repetitions** justify an
extraction, and then you do it immediately. Fewer stay inline (AGENTS.md, evidence rule).

## The domain records its own history

Every domain method changes its rows and records its event **in one transaction**
([ADR-0001](docs/adr/0001-active-record-is-the-truth.md)). Model behaviour lives in concerns named for the capability,
as in Fizzy's `Card::Closeable`:

```ruby
module Task::Closeable
  extend ActiveSupport::Concern

  included do
    has_one :closure, dependent: :destroy
  end

  def close(how:, evidence: nil)
    transaction do
      create_closure!(how:, evidence:)
      update!(status: "feita")
      track_event :closed, particulars: { how:, evidence_id: evidence&.id }
    end
  end

  def reopen(reason:)
    transaction do
      closure&.destroy!
      update!(status: "aberta")
      track_event :reopened, particulars: { reason: }
    end
  end
end
```

- `track_event` comes from `Eventable`. It reads presence, actor and quote from `Current`, never from arguments a
  client could forge.
- Every class 2, 3 and 4 method has its inverse next to it, as `close` and `reopen` above
  ([ADR-0003](docs/adr/0003-autonomy-approvals-and-undo.md)).
- **One writer (C-06).** Outside `app/models/`, nothing calls `update_columns`, `update_all`, `insert_all`,
  `upsert_all`, `delete_all`, `destroy_all` or raw SQL writes on domain tables. The Brain 2 importer is the only
  listed exception. A static test enforces this.
- **Bookkeeping is not a fact.** Volatile markers (`last_seen_at`, `last_pulled_at`, a job's heartbeat) may use
  `update_columns` with no event. Add a one-line comment that names the marker as volatile. The test: would the owner
  care that this row "changed"? If so, it is a domain method with an event.

## CRUD controllers

We model web endpoints as CRUD operations on resources (REST). When an action doesn't map cleanly to a standard CRUD
verb, we introduce a new resource rather than adding custom actions.

```ruby
# Bad
resources :tasks do
  post :close
  post :reopen
end

# Good
resources :tasks, path: "tarefas" do
  resource :closure   # create = close · destroy = reopen
end
```

- **Every action answers HTML and JSON.** The JSON face is the command layer for the CLI and MCP
  ([ADR-0002](docs/adr/0002-the-json-api-is-the-command-layer.md)). Both formats share the strong params, the presence
  and gate checks, and the model call. Only the rendering differs (a Turbo response or a jbuilder envelope).
- **Paths are Portuguese, code is English:** `resources :tasks, path: "tarefas"`. A record's URL uses its code
  (`/tarefas/TASK-0146`), through `to_param`.
- If a state change ever cannot be a resource, write an ADR before adding the verb.

## Conditional returns

In general, we prefer expanded conditionals over guard clauses.

```ruby
# Bad
def candidates_for(title)
  open = tasks.open
  return [] if open.none?
  open.similar_to(title)
end

# Good
def candidates_for(title)
  if (open = tasks.open).any?
    open.similar_to(title)
  else
    []
  end
end
```

Guard clauses can be hard to read, especially when nested. As an exception, a guard clause is fine for an early
return when it sits at the very beginning of the method and the main body is not trivial.

```ruby
def sync_now
  return unless Memory.enabled?

  pending_documents.each_slice(BATCH_SIZE) do |batch|
    retain(batch)
  end
end
```

An early-exit redirect has one spelling: `return redirect_to(...)`. Never use `redirect_to ... and return`, because the
low-precedence `and` breaks silently during refactors.

## Methods ordering

We order methods in classes in the following order:

1. `class` methods
2. `public` methods with `initialize` at the top
3. `private` methods

## Invocation order

We order methods vertically by invocation order. This makes the flow of the code readable from top to bottom.

```ruby
class AutoSync
  def run
    check_services
    fetch_repositories
  end

  private
    def check_services
      repair_hindsight
    end

    def repair_hindsight
      # ...
    end

    def fetch_repositories
      # ...
    end
end
```

## To bang or not to bang

As a general rule, we only use `!` for methods that have a counterpart without `!`. In particular, we don't use `!` to
flag destructive actions: plenty of destructive methods in Ruby and Rails don't end with `!`. `task.close`,
`goal.archive` and `opportunity.promote` raise on invalid input like any Active Record write. The bang is not the
signal.

## Visibility modifiers

We don't add a newline under visibility modifiers, and we indent the content under them.

```ruby
class SomeClass
  def some_method
    # ...
  end

  private
    def some_private_method_1
      # ...
    end

    def some_private_method_2
      # ...
    end
end
```

If a module only has private methods, we mark it `private` at the top and add an extra newline after, but don't
indent.

## Run async operations in jobs

We write shallow job classes that delegate the logic itself to domain models:

- The suffix `_later` marks methods that enqueue a job.
- When a model enqueues a job that calls back into the same class, the synchronous method takes the suffix `_now`.

```ruby
module Original::Memorable
  extend ActiveSupport::Concern

  included do
    after_create_commit :remember_later
  end

  def remember_later
    Memory::RememberJob.perform_later(self)
  end

  def remember_now
    Memory.bank_for(self).retain(memory_document)
  end
end

class Memory::RememberJob < ApplicationJob
  def perform(original)
    original.remember_now
  end
end
```

Further rules:

- **Jobs restore `Current` themselves**: presence, actor and run id. A job enqueued by Auto-sync runs as `unattended`.
  It never inherits the owner.
- **Recurring work is registered once**, in `config/recurring.yml`. The Rotina and Saúde screens read the schedule from
  that same file, so there is no second list to maintain.
- **A job the owner should see runs as a `Run`.** Its steps, state and retry show up live ([`docs/spec/04-ui.md`](docs/spec/04-ui.md)
  §6, E-12).

## Views and frontend

- **ERB with Hotwire.** Turbo Frames for scoped updates, Turbo Streams for broadcasts, and Stimulus only where JS is
  genuinely needed. No client-side framework and no Node in the app.
- **The view never queries.** The controller action loads every collection, aggregate and `includes`, and views render
  only instance variables. A lazy scope handed to a template counts as a query (`.size`, `.any?`, `.each`, a
  `belongs_to` read in ERB), so actions materialise (`.to_a`) or count (one grouped query) everything the page uses.
- **PT-BR in locale files only** (B-11). Every user-facing string goes through `t(".key")`. A raw i18n key on screen is
  a bug.
- **No command strings in the UI** (L-07). No view, locale, toast or error shows a command line, a path or a flag. A
  static test enforces this.
- **daisyUI first, tokens only, closed type scale.** See [`docs/design/ui-style.md`](docs/design/ui-style.md). The
  `b-*` layer is the only custom CSS, and every `b-*` selector must be referenced by a view, helper or Stimulus
  controller. A phantom selector is deleted.
- **Navigation comes from one source**, `lib/nav.rb`, rendered by the layout into the sidebar and the mobile drawer.
  Never fork nav markup per page.
- **Keys press visible controls.** Use `hotkey_button_to` and `hotkey_link_to`, which write `data-action` and
  `aria-keyshortcuts` together ([`docs/design/keyboard.md`](docs/design/keyboard.md)).
- **Agent text is untrusted** (U13). Briefs, summaries, notes and question threads go through the `agent_text` helper,
  which renders minimal Markdown to escaped HTML, falls back to plain text on malformed code spans, and builds code
  chips from the data. `raw` and `html_safe` are forbidden in views except in an allow-list a static test checks.
  CLI and terminal outputs strip ANSI/ESC control sequences from untrusted text.
- **The section extraction rule.** A page view that grows past about 300 lines, or that mixes four or more
  independently shipping sections, is split into per-section partials owned by its page directory
  (`tasks/_board_column`, `goals/_deliverables`). Do this on the next change that touches the page, never as a
  standalone refactor. Sections keep their DOM ids so Turbo targets don't move. A partial moves to `shared/` only when
  a third page wants it.

## Talking to the outside world

- **Only `Outbound` opens connections to non-loopback hosts** ([`docs/spec/01-architecture.md`](docs/spec/01-architecture.md)
  §7). Never use `Net::HTTP`, `URI.open`, sockets or a shell `curl` anywhere else. A static test enforces this.
  Remote provider `base_url`s require `https`, and switching providers clears the previous vendor's credential.
- **A new flow of the owner's data to a third party** (a new provider, a new kind of data to a provider already in
  use, an existing provider in a new place) adds a new `Outbound` purpose. Say so in the PR, update the Privacidade
  screen's copy, and add a privacy test. Reviewers, human or agent: call this out when you see it.

## Tests

The full guide is [`docs/engineering/testing.md`](docs/engineering/testing.md).

- **Minitest with fixtures**, Rails built-ins only. Prefer existing fixtures over creating records in code, and add a
  fixture when a scenario repeats. Fixtures are the bakery demo, always fictional.
- **Test names start with a verb**, never "should": `test "closes the task with evidence"`, not
  `test "should close"`.
- Use `_path` helpers instead of `_url` in controller and integration tests, unless the host matters.
- **System tests assert DOM structure** (targeted selectors, visible content), never just a 200.
- **Cover multiple paths:** conditions, boundaries (empty, max, invalid, unicode including U+2028, U+2029 and U+0085),
  exceptions, and every presence (owner, agent, agent relaying, unattended). A happy-path-only test is a finding.
- **No real network.** WebMock is on for every test. Recorded fixtures (VCR) stand in for providers.
- **Migrations:** foreign keys and indexes on every reference, `null: false` where the column is owned, and
  reversible. Commit `db/schema.rb` with the migration. Guard `add_foreign_key` with `foreign_key_exists?`: re-adding
  a constraint that `create_table` already declared rebuilds the table on SQLite.

## Naming and language

- **Code identifiers, comments and commit messages are in English.** The product's language is PT-BR, through locale
  files.
- **Enum values are data, in PT-BR**, exactly as Brain 2 stores them (`aberta`, `fazendo`, `em-espera`, `fechar-acao`).
  Models expose them through constants and scopes (`Task::STATUSES`, `Task.open`), never by literal strings scattered
  around the code.
- **Product vocabulary** follows the glossary ([`docs/product/brain.md`](docs/product/brain.md)) and
  `config/locales/pt-BR.yml`. Check there before inventing a term.
- `snake_case` for methods and variables, `CamelCase` for classes. RuboCop (Omakase) decides formatting, so don't
  relitigate it in review.
