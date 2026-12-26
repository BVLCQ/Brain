# Seu agente (F-09, U4): the agents Brain connects, as Configurações › Agentes reads them (Harness::Roster), and the one he
# picked. Finding one only highlights it: none is picked for him, not even the only one on this computer. One that already
# works with Brain is his earlier pick, so the step opens on it.
#
# Two questions, each with its own answer. Whether the step is done (`AgentChoice.connected?`): any agent of his reaches Brain,
# which the list of steps, Visão geral and the resume read. Whether the one he picked is connected (`#connected?`): the stage's
# words and Continuar read it, for the page is about that one.
class Setup::AgentChoice
  # An agent Conectar left connected, or a token he made for one Brain does not connect by itself.
  def self.connected?
    Harness.connected.where(cli_installed: true).exists? || token?
  end

  def self.token?
    AccessToken.active.for_other_agent.exists?
  end

  delegate :entries, to: :@roster

  def initialize(kind = nil)
    @asked = kind.to_s
    @roster = Harness::Roster.new
  end

  # What the address of the step keeps of his pick, or nil.
  def key
    @key ||= ([ @asked ] & [ *entries.map(&:kind), Harness::Roster::OTHER ]).first || picked_before
  end

  def other?
    key == Harness::Roster::OTHER
  end

  # The agent he picked, or nil: none, or one of another kind.
  def entry
    @roster[key] if key
  end

  def connected?
    other? ? self.class.token? : entry.present? && entry.connected?
  end

  # Whether a job of the one he picked is under way: he may go on meanwhile (E-12).
  def busy?
    entry.present? && entry.busy?
  end

  def found
    entries.select(&:detected)
  end

  # The stage he is at: Procurar while there is nothing here to pick, Escolher, or Conectar e testar.
  def stage
    if key then :connect
    elsif found.any? then :choose
    else :search
    end
  end

  # Where the one he picked stands, for the last stage's words: a key of `setup.agent.connect.standings`.
  def standing
    if key.nil? then :none
    elsif other? then connected? ? :token : :no_token
    elsif !connected? then :waiting
    elsif entry.state == :failed then :stopped
    else :connected
    end
  end

  def done?
    standing.in?(%i[ connected token ])
  end

  # What is still to do, for the words of a refused Continuar: a key of `setup.agent.missing`.
  def missing
    if key.nil? then :none
    elsif other? then :other
    else entry.state
    end
  end

  private
    # What works or is about to comes before what stopped: a job under way, a connection, a token; then a job that stopped, or
    # what a Desconectar left.
    def picked_before
      at(:running) || at(:connected) || (Harness::Roster::OTHER if self.class.token?) || at(:failed) || at(:leftover)
    end

    def at(state)
      entries.find { it.state == state }&.kind
    end
end
