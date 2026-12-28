# A probe of a connection (P6-01a, spec/06 §4, ADR-0007, the P0-07 report): one restricted run of the agent asks its
# connector for the Google tools it can call, each with the inputs its declaration names, and the answer — the
# agent's own text, untrusted — is parsed and stored here as data, one immutable row per probe. What the availability
# and the capabilities read is the stored inputs, never the connector's name: replacing a file's content is present
# only where `update_file` lists a `content` input, and the private event mark only where `create_event` lists
# `extendedProperties` (P0-07: neither exists on Claude Code's connector today, and Conexões says so in plain words).
#
# The probe run itself allows the agent no tool at all (Harness::Restriction::NO_TOOLS): it asks a question about the
# agent's own connectors, and must never touch Google — not even to read — nor Brain.
class Connections::Probe < ApplicationRecord
  # The connection this probe reads: the extension whose connector the agent exposes. The first is Google's (ADR-0007,
  # P6-01a); a further connection probes under its own extension's name.
  CONNECTION = "google"

  # A tool of one of Google's connectors, as an agent names it: by its server, Gmail's included, which does not say Google.
  GOOGLE_TOOL = /\Amcp__(?:(?!__).)*(?:google|gmail)/i

  STATUSES = %w[ ok falhou ].freeze

  # The capabilities a door may need, each the tool operation and the input that carries it (P0-07 §2). The operation
  # is matched by the tool's own name — the segment after the last `__` of the full name the agent reports — so no
  # connector's name is baked in.
  CAPABILITY_INPUTS = {
    "replace_file_content" => [ "update_file", "content" ],
    "private_event_mark" => [ "create_event", "extendedProperties" ]
  }.freeze

  # Guards against an answer that rambles: no more tools than this are stored from one probe, and no name or input
  # longer than these, and none with a control character — an answer is data, never a carrier for them.
  MAX_TOOLS = 200
  MAX_NAME = 120
  MAX_INPUTS = 64
  MAX_INPUT = 60
  # The scan of an answer for its document is capped: an answer that pads the document past this many characters is
  # no answer Brain reads, so the work on agent-controlled text stays bounded (the fix round of PR #33).
  SCAN_MAX = 1_000_000
  UNPRINTABLE = /[\u0000-\u0008\u000b-\u001f\u007f]/

  validates :connection, presence: true, format: { with: /\A[a-z][a-z0-9_]{1,39}\z/ }
  validates :status, inclusion: { in: STATUSES }
  validate :tools_are_a_list

  class << self
    # The newest probe of a connection, ok or not, or nil when none stands.
    def latest(connection)
      where(connection:).order(:created_at, :id).last
    end

    # The newest that is an answer, which none that failed since takes away.
    def last_answer(connection) = where(connection:, status: "ok").order(created_at: :desc, id: :desc).detect(&:ok?)

    # The probe run's question. The answer must be one JSON document and nothing else: each Google tool the agent's
    # connector exposes, with the exact name it is called by and every input its declaration names.
    def prompt
      I18n.t("connections.probe.prompt")
    end

    # Reads the agent's answer into a row: `ok` with the tools it named, or `falhou` with Brain's words for why.
    # Tolerant of the prose and the fences around the document, strict of its shape: `tools` must be a list of
    # entries each carrying a `name`; an entry without one is skipped, and so is another connector's.
    # A document without the list, or with none of Google's in it, is no answer.
    # The answer is agent text: nothing of it but the parsed data is ever kept.
    def read(answer, connection:)
      document = document_in(answer.to_s)

      unless document.is_a?(Hash) && document["tools"].is_a?(Array)
        return new(connection:, status: "falhou", tools: [], message: I18n.t("connections.probe.failures.unreadable"))
      end

      tools = document["tools"].filter_map { tool_in(it) }.select { it[:name].match?(GOOGLE_TOOL) }.first(MAX_TOOLS)
      return new(connection:, status: "falhou", tools:, message: I18n.t("connections.probe.failures.nothing")) if tools.empty?

      new(connection:, status: "ok", tools:)
    end

    # The verdict on a door's tools: `nil` when no ok probe of this connection stands, or the tools the last ok
    # probe did not find — the reason the door cannot run (spec/06 §2: a door whose tools the connector lacks stays
    # off, and Conexões gives the reason). A failed or absent probe leaves the state unknown, and refuses nothing; so does one that
    # another agent answered.
    def missing_tools(tools, connection)
      probe = latest(connection)
      return unless probe&.ok? && probe.of_the_doors_agent?

      named = probe.tool_names
      tools.filter_map { |tool| tool unless named.include?(tool.to_s) }.presence
    end

    # The same for a door, whichever extension declares it: its extension's own connection, and for the tools of Google's
    # connector, Google's, since Foco's door goes through that one too.
    def missing_for(setting)
      missing_tools(setting.tools, setting.extension) || missing_tools(setting.tools.grep(GOOGLE_TOOL), CONNECTION)
    end

    # Whether a probe run of this connection is still unfinished (queued or running): while one is, Sondar stands
    # disabled and a second one is refused — the prototype's `iniciar` never starts a second job (E-12, the fix
    # round of PR #33).
    def probe_active?
      Run.where(kind: "connection_probe", status: Run::STATUSES.values_at(:queued, :running)).any? do |run|
        run.arguments["connection"] == CONNECTION
      end
    end

    private
      def tool_in(entry)
        return unless entry.is_a?(Hash)

        name = entry["name"]
        return unless name.is_a?(String) && name.present? && name.length <= MAX_NAME && !name.match?(UNPRINTABLE)

        inputs = Array(entry["inputs"]).first(MAX_INPUTS).filter_map do |input|
          input if input.is_a?(String) && input.present? && input.length <= MAX_INPUT && !input.match?(UNPRINTABLE)
        end

        { name:, inputs: }
      end

      # The document in the answer, whole or inside the prose and fences around it: the first `{` whose braces close
      # into something that parses as one JSON object. The scan works on the first SCAN_MAX characters only.
      def document_in(answer)
        return unless answer.valid_encoding?

        answer = answer.first(SCAN_MAX)
        answer.length.times do |at|
          next unless answer[at] == "{"

          depth = 0
          in_string = false
          escaped = false
          answer[at..].each_char.with_index do |char, offset|
            if in_string
              if escaped then escaped = false
              elsif char == "\\" then escaped = true
              elsif char == "\"" then in_string = false
              end
              next
            end

            case char
            when "{" then depth += 1
            when "}" then depth -= 1
            when "\"" then in_string = true
            end

            next unless depth.zero?

            parsed = parse(answer[at, offset + 1])
            return parsed if parsed
          end
        end

        nil
      end

      def parse(candidate)
        JSON.parse(candidate) if candidate
      rescue JSON::ParserError
        nil
      end
  end

  # One that named no tool of Google's says nothing of what the connector has: the agent did not see it. Until P4-13h Brain itself hid it, and
  # kept that as `ok`, with no words of its own.
  def ok? = status == "ok" && google_tools.any?
  def message = super || (I18n.t("connections.probe.failures.nothing") if status == "ok" && google_tools.empty?)

  # A row from before P4-13h may hold another connector's too.
  def google_tools = tools.select { it["name"].to_s.match?(GOOGLE_TOOL) }

  # The agent that answered, or nil: its run keeps it, and of a run from before P8-04d nobody knows. Probes run one at a time,
  # so the run is the last one that started before this row.
  def harness
    Run.where(kind: "connection_probe", created_at: ..created_at).order(:id).last&.harness
  end

  # Whether what it says is of the agent that would run a door now (Doors::AgentRun.agent): each has a connector of its own.
  def of_the_doors_agent? = harness.present? && harness == Doors::AgentRun.agent

  # The tools' full names, as the agent reports them: what a door's declared list is matched against.
  def tool_names
    google_tools.pluck("name")
  end

  # A door's availability on Conexões (spec/06 §2: each door shows available or unavailable, with the reason):
  # `unprobed` while no probe stands, `nobody` with no agent to run it, `other` when it was not that one who answered, `failed` with the probe's own message while the last one failed, `available`
  # when the probe lists every tool the door declares, or `unavailable` with the tools it no longer finds. The run
  # guard is `missing_tools`, which only a successful probe informs.
  def availability_of(door_setting)
    return [ :unprobed, nil ] unless persisted?
    return [ Doors::AgentRun.agent ? :other : :nobody, nil ] unless of_the_doors_agent?
    return [ :failed, message ] unless ok?

    missing = (door_setting.tools || []).filter_map { |tool| tool unless tool_names.include?(tool.to_s) }.presence
    missing ? [ :unavailable, missing.join(", ") ] : [ :available, nil ]
  end

  # Whether the connector's answer carries this capability (Connections::Probe::CAPABILITY_INPUTS), read from the
  # inputs — never inferred from the connector's or the agent's name.
  def capability?(key)
    tool, input = CAPABILITY_INPUTS.fetch(key)
    google_tools.any? { |entry| entry["name"].to_s.end_with?("__#{tool}") && Array(entry["inputs"]).include?(input) }
  end

  # Like every event, a probe's row is never changed once written: a new probe is a new row.
  def readonly?
    persisted? || super
  end

  private
    def tools_are_a_list
      errors.add(:tools, :invalid) unless tools.is_a?(Array) &&
        tools.all? { |tool| tool.is_a?(Hash) && tool["name"].is_a?(String) && Array(tool["inputs"]).all?(String) }
    end
end
