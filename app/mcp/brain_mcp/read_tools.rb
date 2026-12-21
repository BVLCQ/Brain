require "mcp"

module BrainMcp
  # Brain 2's read tools (F-05, spec/03 §5, P4-04): under the names its MCP server served them, with its descriptions
  # and its input schemas, answering its output shapes over the query objects the pages are built from (the checklist's
  # reading B). Each is one MCP tool, read-only, listed to a token that holds `read` whatever its presence. A call runs
  # under the write guard with `Current` set from the token, so a read never writes and nothing one call sets leaks into
  # the next; a refusal is a tool error in F-06's one shape, never Brain 2's `{"erro": …}` dict. The answer itself is
  # Brain 2's, bare: no envelope, as JSON escaped for a terminal (Brain::SafeJson).
  #
  # Not here: `brain_health`, which is P4-03's group (`brain_health.checks`); `brain_query` (P4-04a) and the portfolio's
  # four tools (P4-04b). Every name is reserved from the groups by BrainMcp::Group::READ_TOOLS.
  module ReadTools
    S = { "type" => "string" }
    I = { "type" => "integer" }
    B = { "type" => "boolean" }

    Definition = Data.define(:name, :params, :required, :reader)

    # The lists a task sits on (Task::LISTS), as `brain_actions` filters them and declares in its schema.
    LISTS = Task::LISTS.freeze
    LISTS_KIND = { "type" => "string", "enum" => LISTS }.freeze

    # In Brain 2's order (mcp_server.py TOOLS), its params and their types as it declared them.
    DEFINITIONS = [
      Definition.new(name: "brain_overview", params: {}, required: [], reader: :overview),
      Definition.new(name: "brain_search", params: { "query" => S, "limit" => I }, required: %w[ query ], reader: :search),
      Definition.new(name: "brain_project", params: { "id" => S }, required: %w[ id ], reader: :project),
      Definition.new(name: "brain_person", params: { "name" => S }, required: %w[ name ], reader: :person),
      Definition.new(name: "brain_decisions", params: { "project" => S, "person" => S, "since" => S }, required: [], reader: :decisions),
      Definition.new(name: "brain_actions", params: { "list" => LISTS_KIND, "project" => S, "owner" => S, "include_closed" => B }, required: [], reader: :actions),
      Definition.new(name: "brain_timeline", params: { "days_back" => I, "days_ahead" => I }, required: [], reader: :timeline),
      Definition.new(name: "brain_wins", params: { "weeks" => I }, required: [], reader: :wins),
      Definition.new(name: "brain_read", params: { "path" => S }, required: %w[ path ], reader: :read)
    ].freeze

    # What Brain 2 read when a param was absent.
    DEFAULTS = { "limit" => Search::Query::LIMIT, "days_back" => 30, "days_ahead" => 30, "weeks" => 4 }.freeze

    # The integer params' bounds: outside them a call is `usage`, where Brain 2 would have run with any number. The
    # timeline's days sit inside the window the timeline answers (Timeline::BACK_DAYS / AHEAD_DAYS): Brain 2's schema
    # promised 0 a 3660, yet days_back: 365 was answered with the window's edge, silently — here the call is refused,
    # and the help says the window.
    BOUNDS = { "limit" => [ 1, 200 ], "days_back" => [ 0, Timeline::BACK_DAYS ], "days_ahead" => [ 0, Timeline::AHEAD_DAYS ], "weeks" => [ 1, Win::Weeks::WEEKS ] }.freeze

    # The string params that are dates (AAAA-MM-DD).
    DATES = %w[ since ].freeze

    # Brain 2's `brain_wins` shows the newest twenty deliveries, and its `brain_read` cuts at sixty thousand characters.
    DELIVERIES_SHOWN = 20
    READ_CHARS = 60_000

    ANNOTATIONS = { read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false }.freeze

    class << self
      def names
        DEFINITIONS.map(&:name)
      end

      def find(name)
        DEFINITIONS.find { it.name == name.to_s }
      end

      # The tools a token sees: every one on a call, so a token without `read` is refused in the command layer's words
      # (not the gem's unknown tool), else only those it holds the scope for. Every presence may read.
      def tools_for(access, calling: false)
        if access.nil? || !(calling || access.scopes.include?("read"))
          []
        else
          DEFINITIONS.map { tool(it) }
        end
      end

      # The tool as tools/list shows it: Brain 2's name, description and schema, read-only by its hints. The gem binds
      # the block to the tool, so the module is named, not assumed.
      def tool(definition)
        read_tools = self

        MCP::Tool.define(name: definition.name, description: description(definition), input_schema: input_schema(definition), annotations: ANNOTATIONS) do |server_context:, **arguments|
          access = Access.from(server_context.auth_info)
          read_tools.respond(read_tools.call(access, definition, arguments))
        rescue Brain::Error => error
          read_tools.respond({ "ok" => false, "error" => error.to_h.stringify_keys }, error: true)
        end
      end

      # The answer as the tool's text: Brain 2's JSON, escaped for a terminal; a refusal is a tool error.
      def respond(body, error: false)
        MCP::Tool::Response.new([ { type: "text", text: Brain::SafeJson.generate(body.as_json) } ], error:)
      end

      def description(definition)
        I18n.t(definition.name, scope: "mcp.read_tools")
      end

      # Brain 2's `_schema`: its properties and nothing else. No `required`, as the groups' schemas: a call without a
      # required param is refused by `judge`, in the command layer's words, not the gem's.
      def input_schema(definition)
        properties = definition.params.to_h do |name, spec|
          [ name, spec.merge("description" => I18n.t(name, scope: "mcp.read_tools.params", default: nil)).compact ]
        end

        { type: "object", properties:, additionalProperties: false }
      end

      # One call, judged before anything is read: the scope, then the params, each by its type (Brain 2's schema was
      # declared, not checked; here an unknown or mistyped param is `usage`, as every command's is).
      def call(access, definition, arguments)
        if access.nil? || !access.scopes.include?("read")
          raise Brain::Error::ForbiddenPresence.new(I18n.t("brain.errors.scope_required", needed: "read"))
        end

        params = judge(definition, arguments)

        Current.set(presence: access.presence, scopes: access.scopes, via: "mcp") do
          ActiveRecord::Base.while_preventing_writes { public_send(definition.reader, params) }
        end
      end

      def judge(definition, arguments)
        unless arguments.is_a?(Hash)
          raise Brain::Error::Usage.new(I18n.t("brain.errors.params_object"), field: "arguments")
        end

        arguments = arguments.deep_stringify_keys
        if (extra = arguments.keys - definition.params.keys).any?
          raise Brain::Error::Usage.new(I18n.t("brain.errors.param_unknown", field: extra.first), field: extra.first)
        end

        definition.params.filter_map do |name, spec|
          value = arguments[name]
          if value.nil?
            raise Brain::Error::Usage.new(I18n.t("brain.errors.param_missing", field: name), field: name) if definition.required.include?(name)
          else
            [ name, judge_value(name, spec, value) ]
          end
        end.to_h
      end

      # Judged as the command layer judges a command's params, in its words: the type is the schema's, a list param
      # is one of its choices, a text is capped, a date is a date, and a number sits in its bounds.
      def judge_value(name, spec, value)
        type = spec["type"]
        unless type_of(type).include?(value.class)
          raise Brain::Error::Usage.new(I18n.t("brain.errors.param_type", field: name, type:), field: name)
        end
        if type == "string"
          raise Brain::Error::Usage.new(I18n.t("brain.errors.param_too_long", field: name, max: Brain::Commands::Declaration::MAX_LENGTH), field: name) if value.length > Brain::Commands::Declaration::MAX_LENGTH
          raise Brain::Error::Usage.new(I18n.t("brain.errors.param_date", field: name), field: name) if DATES.include?(name) && !code_date(value)
          if spec["enum"] && !spec["enum"].include?(value)
            raise Brain::Error::Usage.new(I18n.t("brain.errors.param_enum", field: name, values: spec["enum"].to_sentence(two_words_connector: " ou ", last_word_connector: " ou ")), field: name)
          end
        elsif type == "integer"
          low, high = BOUNDS.fetch(name)
          raise Brain::Error::Usage.new(I18n.t("brain.errors.param_below", field: name, min: low), field: name) if value < low
          raise Brain::Error::Usage.new(I18n.t("brain.errors.param_above", field: name, max: high), field: name) if value > high
        end
        value
      end

      def type_of(type)
        { "string" => [ String ], "integer" => [ Integer ], "boolean" => [ TrueClass, FalseClass ] }.fetch(type)
      end

      def code_date(value)
        Date.iso8601(value)
        true
      rescue Date::Error
        false
      end

      # ── the tools, in Brain 2's order ───────────────────────────────────────────────────────────────────────────

      # Brain 2's `_overview`: today, its fourteen counts, each goal with its projects' progress and health, the agenda
      # of the next seven days and the open proposals. Focus plans are the focus extension's, not built: null.
      def overview(_params)
        { today: Current.today, counts: Counts.new.to_h, goals: PlanningTree.new.goals.map { overview_goal(it) }, agenda_7d: Cockpit.new.agenda,
          proposals: Proposal.open_briefs, focus: nil }
      end

      def overview_goal(goal)
        { id: goal.id, title: goal.title, status: goal.status, progress: goal.progress, health_label: goal.health.label, declared: goal.declared,
          projects: goal.projects.map do |project|
            { id: project.id, title: project.title, progress: project.progress, health: health_of(project.health), next_due: project.next_due }
          end }
      end

      # Brain 2's search: the records the index ranks best, each with its kind, code, title, date and rank, a partial
      # match marked as Brain 2 marked it; with nothing found, Brain 2's words. `path` is null: Brain has no vault, and
      # an artifact is named by its original's code.
      def search(params)
        query = Search::Query.new(params.fetch("query"), limit: params.fetch("limit", DEFAULTS["limit"]))
        hits = query.records.map { hit_of(it, partial: query.partial?) }

        hits.any? ? hits : { resultado: I18n.t("mcp.read_tools.nothing") }
      end

      def hit_of(record, partial:)
        hit = { kind: I18n.t(record.class.name.demodulize.underscore, scope: "search.kinds"), id: search_code_of(record), title: search_title_of(record),
          date: search_date_of(record), path: nil, score: -record.hit.score }
        hit[:match] = "parcial" if partial
        hit
      end

      def search_code_of(record)
        if record.is_a?(Person)
          record.slug
        elsif record.is_a?(Artifact)
          record.original.code
        else
          record.code
        end
      end

      def search_title_of(record)
        if record.is_a?(Person)
          record.name
        elsif record.is_a?(Original)
          record.artifact&.title || record.file.filename.to_s
        else
          record.title
        end
      end

      def search_date_of(record)
        case record
        when Task then record.due_on || record.opened_on
        when Decision then record.decided_on
        when Win then record.delivered_on
        when Artifact then record.occurred_on
        end
      end

      # Brain 2's `_project`: the project's page, with its decisions and its tasks by list answered whole.
      def project(params)
        code = Codes.parse(params.fetch("id").to_s)
        page = Project.find_by(code: code)&.then { Project::Page.new(it) }
        raise Brain::Error::NotFound.new(I18n.t("mcp.read_tools.not_found", record: "projeto", id: params["id"])) unless page

        decisions = Decision::Log.new.rows.index_by { it.id }
        rows = Task::Row.of(Task.where(code: page.actions.values.flatten)).index_by { it[:id] }

        { **page.to_h.slice(:id, :title, :goal, :goal_title, :status, :progress, :deliverables, :people, :timeline, :next_due), health: health_of(page.health),
          decisions: page.decisions.filter_map { decisions[it] }, actions: page.actions.transform_values { |list| list.filter_map { rows[it] } } }
      end

      # Brain 2's `_person`: the one person a name, alias or e-mail answers to, as Pessoas' row; none is `not_found`, and
      # several are `ambiguous` with the candidates, as `people.resolve` answers.
      def person(params)
        People.new.find(Person.resolve(params.fetch("name")).slug).to_h
      end

      # Brain 2's `_decisions`: every decision, filtered by project (any form of its code, and a project nothing is named
      # by matches nothing, as its exact compare did), by a decider's slug and by the earliest date.
      def decisions(params)
        rows = Decision::Log.new.rows
        if params.key?("project")
          code = Codes.parse(params["project"].to_s)
          return [] unless code

          rows = rows.select { it.project == code }
        end
        rows = rows.select { it.decided_by.include?(params["person"]) } if params.key?("person")
        rows = rows.select { it.date.to_s >= params["since"] } if params.key?("since")
        rows
      end

      # Brain 2's `_actions`: the open tasks, the closed ones too when asked, by list, project and owner, each without
      # its history. A project or an owner nothing matches answers nothing, as Brain 2's exact compares did.
      def actions(params)
        project = Project.find_by(code: Codes.parse(params["project"].to_s)) if params.key?("project")
        owner = Person.find_by(slug: params["owner"]) if params.key?("owner")
        if params.key?("project") && !project || params.key?("owner") && !owner
          []
        else
          scope = params["include_closed"] ? Task.all : Task.active
          scope = scope.where(list: params["list"]) if params.key?("list")
          scope = scope.where(project:) if project
          scope = scope.where(owner:) if owner

          Task::Row.of(scope.order(:code)).map { it.except(:history) }
        end
      end

      # Brain 2's `_timeline`: what happened in the last `days_back` days and what is due in the next `days_ahead`.
      def timeline(params)
        back = Current.today - params.fetch("days_back", DEFAULTS["days_back"])
        ahead = Current.today + params.fetch("days_ahead", DEFAULTS["days_ahead"])
        timeline = Timeline.new

        { past: timeline.past.select { it.date >= back }, future: timeline.future.select { it.date <= ahead } }
      end

      # Brain 2's `brain_wins`: the last `weeks` weeks and the counts of the last thirty days, with the newest twenty
      # deliveries.
      def wins(params)
        weeks = Win::Weeks.new

        { weeks: weeks.weeks.first(params.fetch("weeks", DEFAULTS["weeks"])), last_30d: weeks.last_30d, deliveries: Win::Log.new.rows.first(DELIVERIES_SHOWN) }
      end

      # Brain 2's `_read`: a text Brain holds, up to sixty thousand characters. The path names an original by its code,
      # by its file's name or by the path Brain 2 kept it at (RAW/…, PROCESSED/…); nothing of it reaches a folder.
      def read(params)
        path = params.fetch("path").delete_prefix("/").delete_prefix("vault/")
        original = original_at(path)
        raise Brain::Error::NotFound.new(I18n.t("mcp.read_tools.not_found", record: "caminho", id: path.truncate(80))) unless original

        text = Original::Text.new(original)
        raise Brain::Error::Validation.new(text.note) if text.note

        slice = text.slice(offset: 0, limit: READ_CHARS)
        { path:, truncated: slice.total > READ_CHARS, text: slice.text }
      end

      # A Brain 2 path names an original through the event the importer recorded: a RAW path through the capture, a
      # PROCESSED one through the artifact written from it (its Brain 2 id rides in the envelope).
      def original_at(path)
        if (code = Codes.parse(path)) && (original = Original.find_by(code:))
          original
        elsif (event = Event.find_by(action: "original_captured", source: path))
          event.eventable
        elsif (artifact = written_from(path)&.eventable)
          artifact.original
        else
          named_by_filename(path)
        end
      end

      # The last way a path names an original, by its file's name: two originals may share it, and `find_by` would
      # answer whichever row came first, leaving the agent unable to tell which document it read. Past one, a refusal
      # names the codes, the oldest first (F-06's shape).
      def named_by_filename(path)
        named = Original.joins(file_attachment: :blob).where(active_storage_blobs: { filename: path.split("/").last })
          .order(:code).limit(2).to_a
        raise Brain::Error::Ambiguous.new(I18n.t("mcp.read_tools.ambiguous", value: path.split("/").last, candidates: named.map(&:code).join(", ")),
          candidates: named.map(&:code)) if named.many?

        named.first
      end

      def written_from(path)
        Event.where(action: "v2_artifact_added").find_by("json_extract(particulars, '$.v2.id') = ?", path)
      end

      private
        # Brain 2's health dict: the level, its label and the reason (Brain's Health also names where a goal's came from).
        def health_of(health)
          { level: health.level, label: health.label, reason: health.reason }
        end
    end
  end
end
