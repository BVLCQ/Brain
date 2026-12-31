# The frame around every page (spec/04 §3): the nav registry's entries (those of the extensions that are on among them,
# P2-12) with the page's own marked and Revisão's count, or Configurações' sections in their place on its own pages (P-28),
# the owner, one status per dependency (memória, agente) and the version. The controller builds it once per page, so the
# layout never queries.
class Shell
  # `state` picks the status's wording; `level` its dot (success, warning, neutral). `name` is data (an agent's name).
  Status = Data.define(:key, :state, :level, :name)

  # `review_count` is Revisão's, on its entry in the sidebar. The page may read the same queue (Início's Precisa de você).
  attr_reader :review_queue, :review_count, :owner, :statuses

  # Configurações' sections and the page's own, while he is in there; nil on every other page.
  attr_reader :settings, :setting

  # Each part is read on its own: a table SQLite cannot read leaves its part out, never the page, or Saúde could not open to
  # say it (issue #112).
  def initialize(path:)
    @seen = readable(nil) { Event.last_heard }
    @preference = readable(Preference.new) { Preference.current }
    @entries = readable(Nav::CORE) { Nav.entries(owner_keys: @preference.number_keys) }
    @current = Nav.current(path, entries: @entries)
    if Nav.settings_page?(path)
      @settings = readable(Nav::SETTINGS) { Nav.settings }
      @setting = Nav.current_setting(path, settings: @settings)
    end
    @review_queue = readable(nil) { ReviewQueue.new }
    @review_count = readable(0) { @review_queue&.total.to_i }
    @first_run = false
    @owner = readable(nil) { Person.find_by(owner: true).tap { @first_run = it.nil? } } # nil before the owner's record exists; the foot leads to the setup
    @statuses = [ readable(nil) { memory_status }, readable(nil) { agent_status } ].compact
  end

  # The last event the page was drawn with (Event.last_heard), which it asks after (OwnerPagesChannel): the last there was before
  # anything of it was read, so what is committed while it is drawn counts as not seen. What this same request recorded is on
  # the page it draws, unless another's event came between: the newest is read first, so one that comes as this looks is not seen.
  def seen
    own = Current.recorded_event_ids
    return @seen if own.empty?

    readable(@seen) { Event.last_heard.then { |newest| Event.last_heard(except: own) == @seen ? newest : @seen } }
  end

  # Whether Brain has not met its owner yet: his table was read, and he is not in it (Setup.first_run?).
  def first_run?
    @first_run
  end

  def section(name)
    Nav.section(name, entries: @entries)
  end

  def current?(entry)
    entry == @current
  end

  def badge(entry)
    review_count if entry.badge == :review && review_count.positive?
  end

  def version
    Brain::Constants::VERSION
  end

  # The owner's theme (Aparência › Tema): `auto` follows the system, so the page carries no data-theme.
  def theme
    @preference.theme
  end

  def data_theme
    theme unless theme == "auto"
  end

  # Whether the keys of one letter act (Atalhos), which the page says on its <body>.
  def letter_keys?
    @preference.letter_keys?
  end

  private
    def readable(otherwise)
      yield
    rescue ActiveRecord::StatementInvalid => error
      Rails.error.report(error, handled: true)
      otherwise
    end

    # Memory on with its provider, off by the owner's choice, on with no memory extension turned on (spec/05) or with one whose
    # class does not load (asked by its name alone, never of its server), or on as this computer cannot run it (P5-12).
    def memory_status
      if Memory.mode == "none"
        Status.new(key: :memory, state: :off, level: :neutral, name: nil)
      elsif (provider = Memory.provider).nil?
        Status.new(key: :memory, state: :unprovided, level: :warning, name: nil)
      elsif Memory::Provider.broken?(provider, report: false)
        Status.new(key: :memory, state: :broken, level: :warning, name: nil)
      elsif MemorySetup.current.unsupported
        Status.new(key: :memory, state: :unsupported, level: :warning, name: nil)
      else
        Status.new(key: :memory, state: :on, level: :success, name: nil)
      end
    end

    # The agent seen last, by the name the owner gave it in Configurações › Agentes (F-09), or none connected.
    def agent_status
      if (harness = Harness.connected.order(Arel.sql("last_seen_at IS NULL"), last_seen_at: :desc, id: :asc).first)
        Status.new(key: :agent, state: :connected, level: :success, name: harness.name)
      else
        Status.new(key: :agent, state: :missing, level: :warning, name: nil)
      end
    end
end
