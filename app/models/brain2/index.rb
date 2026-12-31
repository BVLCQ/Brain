# frozen_string_literal: true

# Brain 2's index queries (P4-04a, spec/03 §7), answered in Brain 2's shapes (F-05) over Brain's own database: the
# fiches whose names Brain's own tables hold come from the tables, the rest from Brain 2's index views (spec/02 §4,
# "Brain 2's index views"), all through one read-only SQLite connection — `readonly: true` with `PRAGMA query_only =
# ON`, so a query never writes — at Brain 2's limits: a row cap, an 8 MB value cap, a total cap on one answer's bytes
# (Brain 2 had none: his row and value caps multiply), a soft heap limit and a statement deadline, so a runaway or a
# too-large answer fails cleanly instead of hanging /mcp or the CLI. Brain 2 opened its index file `mode=ro` and set
# `query_only` on it; Brain opens its own file the same way, the way Brain::Updater::Snapshot and Health::Machine open
# a database.
#
# Every connection here is the sqlite3 gem's, the one library Active Record uses. A second SQLite in this process
# (P4-04a drove one through Fiddle for the raw `sql`) loses committed rows: POSIX locks are the process's, so closing
# either library's connection drops the other's locks (issue #74; test/static/one_sqlite_library_test.rb holds it).
# The gem has no face for SQLITE_LIMIT_LENGTH, so the raw `sql` lost three bounds with the second library: a value, or
# a wide row, is built whole (up to SQLite's own 1 GB a value) before the caps judge it; the total is judged between
# rows and no longer between cells; and Ruby's lock is held while SQLite works. A bound that needs another SQLite needs
# another process.
module Brain2
  module Index
    # Brain 2's index.py: QUERY_LIMIT, BUSY_TIMEOUT_MS, SQL_DEADLINE_S, SQL_HEAP_LIMIT and SQL_VALUE_LIMIT.
    ROW_LIMIT = 500
    BUSY_TIMEOUT_MS = 2_000
    DEADLINE_MS = 3_000
    HEAP_LIMIT = 128 * 1024 * 1024
    VALUE_LIMIT = 8 * 1024 * 1024

    # The most bytes one answer may hand over (P4-04a's fix round, the second blocker). Brain 2 had no total bound —
    # his 500-row and 8 MB-value caps multiply to four gigabytes — so the number is Brain's: twice the value cap, one
    # maximal value and its row still answer while their multiplication cannot, and 16 MiB is as much of an agent's
    # answer as SafeJson should carry. Past it the tool says the answer was too large (`sql_heavy`).
    TOTAL_LIMIT = 16 * 1024 * 1024

    # The fetch loop breaks this way when the answer's bytes pass TOTAL_LIMIT; select_rows maps it to `sql_heavy`.
    # Internal control flow, never a face of its own.
    TotalExceeded = Class.new(StandardError)

    # query_actions' own LIMIT, and the first hundred the MCP tool took from its answer.
    ACTIONS_LIMIT = 50
    ACTIONS_SHOWN = 100

    # Brain 2's query_sql FORBIDDEN_SQL: one word of any of these, anywhere in the raw statement, refuses it — a word
    # inside a string literal refuses too, as Brain 2's did.
    FORBIDDEN = /\b(insert|update|delete|drop|attach|detach|pragma|create|alter|vacuum|reindex)\b/i

    # The tables whose rows carry a secret (ADR-0004 item 3: a secret is never read back through any face — a
    # credential's encrypted value, an access token's digest, those of a phone's code and session). Brain2::Index::Wall is what
    # keeps them shut, whatever the spelling; a statement that names one plainly is told so before SQLite sees it.
    SECRET_TABLES = %w[ credentials access_tokens devices ].freeze

    class << self
      # Brain 2's `_query_index`: the entity's fiche, then the person's, then one SELECT, then the open actions with
      # the filters — in its order. A person or entity nothing answers to is Brain 2's success dict, not a refusal.
      def call(params)
        with_connection do |db|
          if (entity = params["entity"].presence)
            fiche(db, entity) || { "resultado" => I18n.t("mcp.read_tools.nothing") }
          elsif (person = params["person"].presence)
            person_fiche(db, person) || { "resultado" => I18n.t("mcp.read_tools.nothing") }
          elsif (sql = params["sql"].presence)
            query_sql(sql)
          else
            actions(db, open: params.fetch("open", true), overdue: params.fetch("overdue", false), project: params["project"].presence)
          end
        end
      end
      # The database opened read-only for the block and closed after it, answering the block's value.
      def with_connection
        db = SQLite3::Database.new(database_path, readonly: true)
        db.busy_timeout = BUSY_TIMEOUT_MS
        db.execute("PRAGMA query_only = ON")
        db.results_as_hash = true
        db.statement_timeout = DEADLINE_MS
        yield db
      ensure
        db&.close
      end

      # Brain 2's query_entity: the row of the entity's table, without `data`, or its last event when the entity has
      # no table of its own (MSG, PUB, FB, FOCUS…); nothing at all when the id is not a code, which is `não consta`.
      def fiche(db, ref)
        id = Codes.parse(ref)
        return nil unless id

        row = entity_row(db, id) || event_row(db, id)
        return { "entity" => id, "found" => false } unless row

        { "entity" => id, "found" => true, **row }
      end

      # Brain 2's query_person: the one person an id or alias answers to, with its other names and what it owes.
      def person_fiche(db, ref)
        slug = resolve_person(db, ref) or return nil
        row = one(db, "SELECT slug AS id, name, role, relation, email FROM people WHERE slug = ?", slug) or return nil

        own_name = Folding.fold(row["name"])
        # In the folded form's order: Brain 2's order was its Python set's iteration, no stable order to keep.
        row["aliases"] = db.execute("SELECT alias_fold FROM aliases WHERE person_id = ? ORDER BY alias_fold", slug)
          .map { it["alias_fold"] }.reject { it == own_name }
        row["actions_open"] = db.get_first_value("SELECT COUNT(*) FROM actions WHERE owner = ? AND is_open = 1", slug)
        row["actions_overdue"] = db.get_first_value(<<~SQL, slug, Current.today.to_s)
          SELECT COUNT(*) FROM actions WHERE owner = ? AND is_open = 1 AND parked = 0 AND due IS NOT NULL AND due < ?
        SQL
        row
      end

      # Brain 2's query_actions, its MCP surface: the open actions by the due day, in one project, the overdue only
      # when asked. The day is bound, as Brain 2's queries bound date('now'); a project nothing is named by matches
      # nothing. Ties follow the code, which is the ledger's order Brain 2's table kept.
      def actions(db, open:, overdue:, project: nil)
        sql = +"SELECT * FROM actions WHERE 1=1"
        args = []
        # Brain 2's open=False asked for everything: no clause at all, not the closed ones alone.
        sql << " AND is_open = 1" if open
        if overdue
          sql << " AND parked = 0 AND due IS NOT NULL AND due < ?"
          args << Current.today.to_s
        end
        if project
          code = Codes.parse(project)
          return [] unless code

          sql << " AND project = ?"
          args << code
        end
        sql << " ORDER BY (due IS NULL), due, id LIMIT #{ACTIONS_LIMIT}"

        rows = db.execute(sql, *args).first(ACTIONS_SHOWN)
        # The list answers Brain 2's rows: is_overdue at the bound day, not the view's read-time column (a view
        # cannot hold a day, as Brain 2's index froze its own at update).
        rows.each { bound_overdue(it) }
        rows
      end

      # Brain 2's query_sql: one read statement only, its rows capped by the wrapper's LIMIT, its values by Brain 2's
      # 8 MB and their sum by the total cap. A word of FORBIDDEN refuses the statement (read on the raw text, as
      # Brain 2 read it), and so does a second one after the trailing semicolons — Brain 2 read `SELECT` only; here a leading `WITH` reads like any other SELECT (the task's reading), its main verb judged
      # where sqlite's grammar puts the query: the word after the CTE bodies' closing paren, so `WITH c AS (SELECT 1)
      # REPLACE INTO actions` is refused and not a parse error. A statement naming a secret-bearing table is refused
      # too, in words of its own (ADR-0004 item 3), the verb and the name judged on the cleaned copy noise_free makes; what
      # that reading misses, SQLite refuses in select_rows, in the same words. The wrapper keeps the statement on lines of its
      # own, so a trailing comment in it cannot swallow the wrapping `)` and the LIMIT.
      def query_sql(stmt)
        stmt = stmt.strip.rstrip(";")
        raise Brain::Error::Usage.new(I18n.t("mcp.read_tools.query.sql_refused"), field: "sql") if stmt.include?(";") || stmt.match?(FORBIDDEN)
        raise Brain::Error::Usage.new(I18n.t("mcp.read_tools.query.sql_secret"), field: "sql") if names_a_secret_table?(stmt)
        raise Brain::Error::Usage.new(I18n.t("mcp.read_tools.query.sql_refused"), field: "sql") unless main_verb(noise_free(stmt))

        select_rows("SELECT * FROM (\n#{stmt}\n) LIMIT #{ROW_LIMIT}")
      end

      private
        # The statement's rows: Brain 2's heap limit, his word-matched errors, and a fetch loop that stops the moment
        # the answer's bytes pass the total cap and trims a value past the 8 MB cap — replaced by a marker, the row
        # marked, never silently. What it may read is the wall's to say, on this connection alone, which nobody else has.
        def select_rows(wrapped)
          with_connection do |db|
            wall = Wall.new
            previous_heap = db.get_first_value("PRAGMA soft_heap_limit")
            db.execute("PRAGMA soft_heap_limit=#{HEAP_LIMIT}")
            total = 0
            rows = []
            db.authorizer = wall
            db.execute(wrapped) do |row|
              total += row.sum { |_, value| value.is_a?(String) ? value.bytesize : 0 }
              raise TotalExceeded if total > TOTAL_LIMIT

              rows << row
            end
            trim_values(rows)
          rescue TotalExceeded
            raise Brain::Error::Usage.new(I18n.t("mcp.read_tools.query.sql_heavy"), field: "sql")
          rescue SQLite3::Exception => error
            raise Brain::Error::Usage.new(I18n.t("mcp.read_tools.query.sql_secret"), field: "sql") if wall.refused?

            # Brain 2's _sql_too_heavy: the words its own messages had, telling a statement past its limits from one
            # that merely cannot run. SQLite's words are `to_s`; the gem's `message` appends the statement itself.
            low = error.to_s.downcase
            heavy = [ "interrupted", "abort", "out of memory", "too big", "string or blob" ].any? { low.include?(it) }
            raise Brain::Error::Usage.new(heavy ? I18n.t("mcp.read_tools.query.sql_heavy") : I18n.t("mcp.read_tools.query.sql_failed", message: error.to_s), field: "sql")
          ensure
            unless previous_heap.nil?
              begin
                db.authorizer = nil
                db.execute("PRAGMA soft_heap_limit=#{previous_heap}")
              rescue SQLite3::Exception
                nil
              end
            end
          end
        end

        # A value past Brain 2's cap does not travel: its cell becomes the marker and the row says so.
        def trim_values(rows)
          rows.each do |row|
            next unless row.any? { |_, value| value.is_a?(String) && value.bytesize > VALUE_LIMIT }

            row.transform_values! { |value| value.is_a?(String) && value.bytesize > VALUE_LIMIT ? I18n.t("mcp.read_tools.query.value_cut") : value }
            row["truncated"] = true
          end
          rows
        end

        # A statement naming a table that carries a secret, so the caller hears it in words. No guard by itself: SQLite reads
        # names this does not ('credentials' in single quotes is a table where one goes), and the wall holds those.
        # Judged on the cleaned copy noise_free makes, so `main."credentials"`, `` `credentials` ``, `CREDENTIALS` or
        # `cred/**/entials` are the same refusal, while a word inside a string literal or a comment names nothing (`SELECT
        # 'credentials'` and `SELECT 1 -- credentials` read on).
        def names_a_secret_table?(stmt)
          cleaned = noise_free(stmt)
          SECRET_TABLES.any? { cleaned.match?(/\b#{it}\b/i) }
        end

        # The statement's main verb, judged on the cleaned copy (a literal is a `?` there, so its parens cannot
        # blind the walk): the first word, or — for a leading WITH — the word after a CTE body's closing paren, for
        # only a comma may follow one first, so a word seen there starts the main query. A read verb comes back, or
        # nil: `WITH c AS (SELECT 1) REPLACE INTO actions` answers REPLACE and is refused; a bare `VALUES (1)` never
        # passed (Brain 2 read SELECT only) and still does not.
        def main_verb(clean)
          words = clean.scan(/[a-z_]+|\(|\)|,/i)
          first = words.first&.downcase
          return "select" if first == "select"
          return nil unless first == "with"

          depth = 0
          body_depth = nil # the depth of a CTE body's paren: an AS seen at depth 0 promises the next one
          body_next = false
          armed = false
          words.drop(1).each do |word|
            case word
            when "("
              depth += 1
              if body_next
                body_depth = depth
                body_next = false
              end
            when ")"
              depth -= 1
              armed = depth.zero? && body_depth == 1
              body_depth = nil if depth < body_depth.to_i
            when ","
              armed = false if depth.zero?
            else
              next unless depth.zero?

              return word.downcase if armed && word.match?(/\A(?:select|values)\z/i)
              return nil if armed # the main query's first word is not a read: REPLACE INTO and its kin refuse here
              body_next = true if word.casecmp?("as")
            end
          end
          nil
        end

        # The cleaned copy the secret check and the verb gate judge (the fix round's first blocker): each string
        # literal one `?` — a literal is data, and a `--` inside one must not swallow the reference after it — and
        # each comment gone entirely, so a comment cannot split a name to slip past (`cred/**/entials` is
        # `credentials` here, as the old gsub had it). Identifier quotes stay: a double-quoted, backticked or
        # bracketed name IS the table's name, and `"credentials"` must refuse. A tiny scanner, not a regex chain:
        # a literal may hold `/*`, a comment may hold a quote, and only the walk knows which opens which.
        def noise_free(stmt)
          cleaned = +""
          state = :code
          index = 0
          while index < stmt.length
            case state
            when :code
              case stmt[index]
              when "'"
                state = :literal
                cleaned << "?"
                index += 1
              when "-"
                if stmt[index + 1] == "-"
                  state = :line_comment
                  index += 2
                else
                  cleaned << "-"
                  index += 1
                end
              when "/"
                if stmt[index + 1] == "*"
                  state = :block_comment
                  index += 2
                else
                  cleaned << "/"
                  index += 1
                end
              else
                cleaned << stmt[index]
                index += 1
              end
            when :literal
              if stmt[index] == "'"
                if stmt[index + 1] == "'"
                  index += 2 # the escaped quote: the literal goes on
                else
                  state = :code
                  index += 1
                end
              else
                index += 1
              end
            when :line_comment
              if stmt[index] == "\n"
                state = :code # the newline is emitted by the code branch, keeping the lines apart
              else
                index += 1
              end
            when :block_comment
              if stmt[index] == "*" && stmt[index + 1] == "/"
                state = :code
                index += 2
              else
                index += 1
              end
            end
          end
          cleaned
        end

        # The database the tool reads: the one Active Record opens.
        def database_path
          ActiveRecord::Base.connection_db_config.configuration_hash.fetch(:database).to_s
        end

        # One row by the entity's prefix: Brain 2's ENTITY_TABLES, over the views and the tables Brain holds. A
        # task's `is_overdue` is recomputed against the bound day — Brain 2's index froze it at its update, and the
        # view's own column is read-time (a view cannot hold a day).
        def entity_row(db, id)
          case Codes.split(id)&.first
          when "TASK"
            row = one(db, "SELECT * FROM actions WHERE id = ?", id)
            bound_overdue(row) if row
            row
          when "GOAL", "PROJ", Codes::DELIVERABLE_SEQUENCE
            one(db, "SELECT * FROM planning WHERE id = ?", id)
          when "DEC"
            one(db, <<~SQL, id)
              SELECT decisions.code AS id, decisions.title, decisions.decided_on AS date, project.code AS project,
                     CASE WHEN decisions.superseded_by_id IS NOT NULL THEN 'substituida' ELSE 'ativa' END AS status,
                     superseded.code AS superseded_by, decisions.context, decisions.rationale, decisions.source, decisions.prov
              FROM decisions
              LEFT JOIN projects project ON project.id = decisions.project_id
              LEFT JOIN decisions superseded ON superseded.id = decisions.superseded_by_id
              WHERE decisions.code = ?
            SQL
          when "WIN"
            one(db, "SELECT * FROM deliveries WHERE id = ?", id)
          when "PROC"
            one(db, "SELECT id, title, area, hours_month FROM processes WHERE id = ?", id)
          when "OPP"
            one(db, "SELECT id, title, area, status, ice, ice_suggested FROM opportunities WHERE id = ?", id)
          when "ASK"
            one(db, "SELECT questions.code AS id, questions.text, questions.status, questions.kind FROM questions WHERE questions.code = ?", id)
          when "PROP"
            one(db, <<~SQL, id)
              SELECT proposals.code AS id, proposals.kind, proposals.status,
                     COALESCE(proposals.target_code, (SELECT tasks.code FROM tasks WHERE tasks.id = proposals.target_id)) AS target
              FROM proposals WHERE proposals.code = ?
            SQL
          end
        end

        # Brain 2's fallback: an entity without a table of its own reads its last event (the ledger's order, which
        # the import preserved). An imported event answers from Brain 2's own envelope; one of Brain's own reads in
        # the same shape from what it records.
        def event_row(db, id)
          row = one(db, "SELECT action, particulars, occurred_on, actor_kind, prov, source, created_at FROM events WHERE code = ? ORDER BY id DESC LIMIT 1", id) or return nil
          envelope = JSON.parse(row["particulars"])["v2"].to_h

          { "type" => envelope["type"] || row["action"].to_s.tr("_", "."),
            "ts" => envelope["ts"] || row["created_at"].to_s,
            "date" => row["occurred_on"],
            "by" => envelope["by"] || Task::Row::BY_OF.fetch(row["actor_kind"], "system"),
            "prov" => envelope["prov"] || row["prov"],
            "source" => envelope["source"] || row["source"],
            "note" => I18n.t("mcp.read_tools.query.event_only") }
        end

        # Brain 2's resolve_person: the folded alias's person, else the exact id. Brain holds only the other names
        # in aliases, so the person's own name folds against people here.
        def resolve_person(db, ref)
          if (row = one(db, "SELECT person_id FROM aliases WHERE alias_fold = ?", Folding.fold(ref)))
            row["person_id"]
          elsif one(db, "SELECT 1 FROM people WHERE slug = ?", ref)
            ref
          else
            db.execute("SELECT slug, name FROM people")
              .find { Folding.fold(it["name"]) == Folding.fold(ref) }&.fetch("slug")
          end
        end

        # Brain 2's is_overdue, at Brain's day: open, not parked ('depois' never runs late), due before the day.
        def bound_overdue(row)
          row["is_overdue"] = (row["is_open"] == 1 && row["parked"] == 0 && row["due"] && row["due"] < Current.today.to_s) ? 1 : 0
        end

        def one(db, sql, *args)
          db.execute(sql, *args).first
        end
    end
  end
end
