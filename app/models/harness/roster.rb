# What Configurações › Agentes shows of each agent Brain connects (the owner's pick C of `cfg-agentes`): whether it is on
# this machine, its harness, the live job of it the card follows, when it last answered Testar agora, and its token's
# scopes. Everything is read here, in a fixed number of queries, so the page renders its instance variables only.
class Harness::Roster
  # What the pages call an agent Brain does not connect by itself, beside the kinds of the ones it does.
  OTHER = "outro".freeze

  # `state` is what the list's dot and line say: :connected, :running (a job under way), :failed (a job stopped on an
  # error, or interrupted), :leftover (a Desconectar the home did not let finish, Harness#leftover?), :detected (on this
  # machine, not connected) or :absent.
  Entry = Data.define(:agent, :harness, :detected, :run, :tested_at, :scopes) do
    def kind = agent.kind
    def name = agent.name
    def connected? = harness.connected? && !harness.leftover?
    # A connected agent whose hook Conectar installs, but which has none: it was connected before Conectar installed
    # hooks (P5-06), and Saúde reads it as `hook_missing` (Harness::Drifting) until Conectar runs again.
    def hook_missing? = connected? && agent.hook? && !harness.hook_installed

    def state
      if run && (run.failed? || run.interrupted?) then :failed
      elsif run&.active? then :running
      elsif harness.leftover? then :leftover
      elsif connected? then :connected
      elsif detected then :detected
      else :absent
      end
    end

    def busy? = state == :running

    # The job the detail's card follows: one under way or stopped, or the last one that ended while the agent is still
    # connected (a job from before a Desconectar is history, in Atividade).
    def card_run = (run if run && (!run.finished? || connected?))

    # Conectar: an agent on this machine with nothing of Brain's installed, and no job of it to try again.
    def connectable? = state == :detected

    def testable? = connected? && !busy?

    # Desconectar also cleans up what a Conectar that stopped halfway, or a Desconectar, left behind.
    def disconnectable? = harness.persisted? && !busy? && (harness.connected? || state == :failed)

    # What a scope's switch asks for: the agent's scopes with that one flipped (reading always stays).
    def flipping(scope)
      %w[ relay write ].to_h { [ it, ((it == scope) ^ scopes.to_a.include?(it)) ? "1" : "0" ] }
    end
  end

  def initialize(machine: Harness.machine)
    @machine = machine
  end

  def entries
    @entries ||= begin
      home = @machine.home
      path = @machine.path
      harnesses = Harness.where(slug: Harness::Agent.all.map(&:kind)).index_by(&:slug)
      runs = latest_runs(harnesses.values)
      tested = tested_at(harnesses.values)
      scopes = live_scopes(harnesses.values)

      Harness::Agent.all.map do |agent|
        harness = harnesses[agent.kind] || Harness.new(slug: agent.kind, name: agent.name, agent_kind: agent.kind)
        Entry.new(agent:, harness:, detected: agent.detected?(home:, path:), run: runs[harness.id],
          tested_at: tested[harness.id], scopes: scopes[harness.id])
      end
    end
  end

  # Whether the PATH holds the CLI's folder, so an agent's shell finds it by its bare name too (ADR-0016 item 8).
  def cli_on_path?
    @machine.on_path?(@machine.command)
  end

  def [](kind)
    entries.find { it.kind == kind.to_s }
  end

  # The agent the detail shows first: the one asked for, else the first connected, else the first on this machine.
  def pick(kind)
    self[kind] || entries.find(&:connected?) || entries.find(&:detected) || entries.first
  end

  private
    # Each harness's newest job that was not canceled, with its steps.
    def latest_runs(harnesses)
      ids = harnesses.map(&:id)
      if ids.any?
        Run.includes(:steps).where(kind: Harness::Connectable::RUN_KINDS).where.not(status: Run::STATUSES[:canceled])
          .where("json_extract(arguments, '$.harness') IN (?)", ids).order(id: :desc).to_a
          .group_by { it.arguments["harness"] }.transform_values(&:first)
      else
        {}
      end
    end

    # When each harness last answered through its registration: the end of its newest job that succeeded.
    def tested_at(harnesses)
      ids = harnesses.map(&:id)
      if ids.any?
        Run.where(kind: Harness::Connectable::RUN_KINDS, status: Run::STATUSES[:succeeded]).where("json_extract(arguments, '$.harness') IN (?)", ids)
          .group("json_extract(arguments, '$.harness')").maximum(:finished_at)
      else
        {}
      end
    end

    def live_scopes(harnesses)
      AccessToken.active.where(harness: harnesses).order(:id).to_a.index_by(&:harness_id).transform_values(&:scopes)
    end
end
