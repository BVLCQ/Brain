# The frame around every page (spec/04 §3): the nav registry's entries (those of the extensions that are on among them,
# P2-12) with the page's own marked and Revisão's count, the owner, one status per dependency (memória, agente) and the
# version. The controller builds it once per page, so the layout never queries.
class Shell
  # `state` picks the status's wording; `level` its dot (success, warning, neutral). `name` is data (an agent's name).
  Status = Data.define(:key, :state, :level, :name)

  attr_reader :review_queue, :owner, :statuses

  def initialize(path:)
    @preference = Preference.current
    @entries = Nav.entries(owner_keys: @preference.number_keys)
    @current = Nav.current(path, entries: @entries)
    @review_queue = ReviewQueue.new.tap(&:total)
    @owner = Person.find_by(owner: true) # nil before the owner's record exists (a fresh install); the foot omits it
    @statuses = [ memory_status, agent_status ]
  end

  def section(name)
    Nav.section(name, entries: @entries)
  end

  def current?(entry)
    entry == @current
  end

  # Revisão's count, on its entry in the sidebar. The page may read the same queue (Início's Precisa de você).
  def review_count
    review_queue.total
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

  private
    # Memory on with its provider, off by the owner's choice, or on with no memory extension turned on (spec/05).
    def memory_status
      if Memory.mode == "none"
        Status.new(key: :memory, state: :off, level: :neutral, name: nil)
      elsif Memory.provider
        Status.new(key: :memory, state: :on, level: :success, name: nil)
      else
        Status.new(key: :memory, state: :unprovided, level: :warning, name: nil)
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
