# What the memory server on this computer was created with, against what he chooses now (issue 407). A container reads its settings
# only as it is created, so the words of the setup are not the server's until the runtime creates it again: an apply that failed or
# was canceled, memory in `none` and the extension off all leave a server set as it was.
#
# The runtime keeps it in its state file as it starts the server (`Memory::Runtime#start_server`): the parts the server runs by
# itself, each with its provider and the hosts outside this computer, never a key nor an address. There may be more than one record:
# a start that met the container and did not end well leaves the old one beside the new, and either may be true. With no record of a
# server that may be here, Brain does not know, and says so.
class Memory::ServerSetup
  # The decider is asked by Brain itself, and by the setup in force.
  PARTS = MemorySetup::Catalog.slots - %w[ decider ]

  class << self
    # A server created now, with this setup: what the runtime keeps. With no provider on, the container gets no setting of his.
    def record(setup)
      parts = Memory.provider ? PARTS.select { setup.runs?(it) } : []
      parts.to_h do |slot|
        [ slot, { "provider" => setup.provider_of(slot), "hosts" => setup.leaves_machine?(slot) ? setup.hosts_of(slot) : [], "network" => setup.on_network?(slot) } ]
      end
    end
  end

  def initialize(setup = MemorySetup.current, state: Memory::Runtime.new.state, on: Memory.provider.present?)
    @setup, @state, @on = setup, state, on
  end

  # Whether a server may be here, by the runtime's record or, with its file lost, by what Brain remembers of one; not once the
  # watch looked and found none.
  def here?
    records.any? || @state.image.present? ||
      (!@state.watch["problem"].in?(%w[ server_missing runtime_missing ]) && (Memory::Document.exists? || Run.where(kind: Memory::Runtime::Kinds.names, status: Run::STATUSES[:succeeded]).exists?))
  end

  def unknown?
    records.empty? && here?
  end

  # The server is not the one his choice would create.
  def stale?
    records.any? && records != [ self.class.record(@setup) ]
  end

  # What it still sends to a provider he does not choose for it now: all it sends, while memory is off for Brain.
  def refused
    records.flat_map { parts_of(it) }.uniq.reject { @on && chosen.include?([ it.slot, it.hosts ]) }
  end

  # In a sentence, or nil when the server does what he chose, or none is here.
  def to_s
    if unknown? then t(@on ? "unknown" : "unknown_off")
    elsif refused.any? then t(@on ? "until" : "still_on", names: refused.map(&:name).uniq.to_sentence)
    end
  end

  private
    def records = @state.made_with

    def chosen
      @chosen ||= parts_of(self.class.record(@setup)).map { [ it.slot, it.hosts ] }
    end

    def parts_of(record)
      record.filter_map do |slot, made|
        MemorySetup::Egress.new(slot:, provider: made["provider"], hosts: made["hosts"], network: made["network"]) if made["hosts"].any?
      end
    end

    def t(key, **values)
      I18n.t(key, scope: "memory_setup.leaving.server", **values)
    end
end
