# Visão geral of Configurações (spec/04 §4; the owner's pick C of `cfg-visao`): one line per section, with its level
# and what it holds now, in plain words. The model reads the settings; the page puts what asks for attention on top and
# files the rest by group.
class Configurations::Overview
  # Worst first. `falta` is a section still empty; `desligado` one the owner turned off.
  LEVELS = %w[ erro aviso falta info ok desligado ].freeze
  ATTENTION = %w[ erro aviso falta ].freeze

  # A source that failed this many reads in a row asks for attention.
  FAILING_READS = 2

  Line = Data.define(:setting, :level, :summary) do
    def attention?
      level.in?(ATTENTION)
    end
  end

  # `setup` is the guided setup's steps, each with where it stands (Setup::Line).
  attr_reader :lines, :extensions_off, :setup

  def initialize
    @setup = setup_lines
    @lines = Nav::SETTINGS.drop(1).map { line_for(it) }
    @extensions_off = Extension.off.order(:name).map { it.manifest&.title || it.name }
  rescue ActiveRecord::StatementInvalid # Extensões' own line says that it could not be read
    @extensions_off = []
  end

  def attention
    lines.select(&:attention?)
  end

  # What is in order, by the group its section sits in, in the menu's order.
  def in_order
    lines.reject(&:attention?).group_by { it.setting.group }
  end

  private
    # A table that cannot be read leaves the setup's card out: Saúde's line says so.
    def setup_lines
      Setup.new.lines
    rescue ActiveRecord::StatementInvalid => error
      Rails.error.report(error, handled: true, context: { overview: "setup" })
      []
    end

    def line_for(setting)
      level, summary = send(setting.key)
      Line.new(setting:, level:, summary:)
    rescue ActiveRecord::StatementInvalid => error
      Rails.error.report(error, handled: true, context: { overview: setting.key })
      Line.new(setting:, level: "erro", summary: I18n.t("health.checks.unread"))
    end

    def health
      findings = Health::Report.current.findings
      problems = findings.reject { it.level == "ok" }

      if problems.any?
        [ problems.any? { it.level == "erro" } ? "erro" : "aviso", summary(:health, :problems, count: problems.size, total: findings.size) ]
      else
        [ "ok", summary(:health, :ok, count: findings.size) ]
      end
    end

    def profile
      if (profile = Profile.order(:id).first)
        [ "ok", [ profile.name, profile.role.presence, summary(:profile, :areas, count: Area.count) ].compact.join(" · ") ]
      else
        [ "falta", summary(:profile, :empty) ]
      end
    end

    def routine
      if (count = Shift.count).positive?
        [ "ok", summary(:routine, :shifts, count:) ]
      else
        [ "falta", summary(:routine, :none) ]
      end
    end

    def agents
      if (names = Harness.connected.order(:name).pluck(:name)).any?
        [ "ok", names.join(", ") ]
      else
        [ "falta", summary(:agents, :none) ]
      end
    end

    def agent_limits
      limits = Configurations::AgentLimits.new
      line = summary(:agent_limits, :on, count: limits.on, total: limits.total)
      [ "ok", limits.refused ? summary(:agent_limits, :with_refused, line:, refused: limits.refused) : line ]
    end

    def memory
      mode, provider = Memory.mode, Memory.provider

      if mode == "none"
        [ "desligado", summary(:memory, :off) ]
      elsif Memory::Provider.broken?(provider)
        [ "aviso", summary(:memory, :broken, mode: I18n.t(mode, scope: "settings.memory.modes")) ]
      elsif (problem = MemorySetup.current.unsupported)
        [ "aviso", problem ]
      elsif provider
        [ "ok", summary(:memory, :on, mode: I18n.t(mode, scope: "settings.memory.modes")) ]
      else
        [ "aviso", summary(:memory, :unprovided, mode: I18n.t(mode, scope: "settings.memory.modes")) ]
      end
    end

    def sources
      sources = Source.all.to_a
      failing = sources.count(&:failing?)

      if sources.empty?
        [ "falta", summary(:sources, :none) ]
      elsif failing.positive?
        [ "aviso", summary(:sources, :failing, count: sources.size, failing:) ]
      elsif (toolless = sources.count(&:toolless?)).positive?
        [ "aviso", summary(:sources, :toolless, count: sources.size, toolless:) ]
      elsif (stopped = sources.count(&:stopped?)).positive?
        [ stopped == sources.count(&:enabled) ? "desligado" : "ok", summary(:sources, :stopped, count: sources.size, stopped:) ]
      else
        [ "ok", summary(:sources, :reading, count: sources.size) ]
      end
    end

    def repositories
      if (count = Repository.count).positive?
        [ "ok", summary(:repositories, :followed, count:) ]
      else
        [ "falta", summary(:repositories, :none) ]
      end
    end

    def connections
      [ "info", summary(:connections, :agent) ]
    end

    def doors
      listed = DoorSetting.listed
      on = listed.select(&:enabled)
      backup = on.any? { it.door == Backup::KIND }
      said = backup ? :on_with_backup : :on
      # A yes of his that stays (J-05): not every send passes by him, and this says so, and whether a round can already use it.
      if on.any?(&:lets_rounds?)
        said =
          if Doors::AgentRun.connectors_alone? then backup ? :on_with_backup_and_let : :on_with_let
          else backup ? :on_with_backup_and_let_not_yet : :on_with_let_not_yet
          end
      end
      [ "ok", summary(:doors, said, count: on.size, total: listed.size) ]
    end

    # Celular: open or not, and never what the extension says of its way, which takes its time.
    def phones
      phones = Configurations::Phones.new

      if phones.leaving.any? then [ "aviso", summary(:phones, :leaving) ]
      elsif phones.way then [ "ok", summary(:phones, :on, count: phones.devices.count(&:let_in?)) ]
      elsif phones.offers.any? then [ "desligado", summary(:phones, :off) ]
      else [ "desligado", summary(:phones, :none) ]
      end
    end

    def privacy
      beside = Configurations::Privacy.new.phones_read? ? :left_beside_phones : :left
      [ "ok", summary(:privacy, beside, count: EgressEntry.remote.allowed.where(created_at: 30.days.ago..).count) ]
    end

    def backup
      standing = Backup::Standing.new

      if standing.failed_run then [ "aviso", summary(:backup, :failed) ]
      elsif standing.weekly? && standing.folder.problem then [ "aviso", summary(:backup, :folder) ]
      elsif standing.awaiting_consent? then [ "aviso", summary(:backup, :consent) ]
      elsif standing.last.nil? then [ "falta", summary(:backup, :none) ]
      elsif standing.incomplete? then [ "aviso", summary(:backup, :incomplete, count: standing.last.incomplete) ]
      elsif standing.late? then [ "aviso", summary(:backup, :late, count: standing.age) ]
      else [ "ok", summary(:backup, :last, count: standing.age) ]
      end
    end

    def update
      [ "info", summary(:update, :version, version: Brain::Constants::VERSION) ]
    end

    def appearance
      [ "ok", summary(:appearance, :theme, theme: I18n.t(Preference.current.theme, scope: "configurations.themes.names")) ]
    end

    # Atalhos (O-09): the keys of one letter off, or Brain's number keys, or how many the owner set or cleared himself.
    def shortcuts
      if !Preference.current.letter_keys?
        [ "ok", summary(:shortcuts, :letters_off) ]
      elsif (count = Preference.current.number_keys.size).positive?
        [ "ok", summary(:shortcuts, :owner, count:) ]
      else
        [ "ok", summary(:shortcuts, :defaults) ]
      end
    end

    def instance
      [ "ok", summary(:instance, :version, version: Brain::Constants::VERSION) ]
    end

    # Extensões: how many of the release's and the installed are on, and an error first.
    def extensions
      list = Extension::InstalledList.new
      on, total = list.cards.count(&:on), list.cards.size

      if (failing = list.cards.count { it.errors.any? }).positive?
        [ "aviso", summary(:extensions, :errors, count: failing, on:, total:) ]
      else
        [ "ok", summary(:extensions, :on, count: on, total:) ]
      end
    end

    def summary(section, state, **details)
      I18n.t("settings.overview.lines.#{section}.#{state}", **details)
    end
end
