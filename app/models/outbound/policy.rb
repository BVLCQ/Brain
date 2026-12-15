# Whether the current settings let a purpose leave the machine (spec/01 §7, H-06, J-07), read afresh for each call,
# before any byte goes. A `local` destination is always allowed: nothing leaves. A `remote` one needs `https` (or a
# private local network) and a setting that opens its purpose:
#
# - a memory slot: memory on (`embed` or `full`) and the owner's typed consent for that slot (H-06). The LLM slot
#   needs `full` mode, as `embed` runs no LLM (spec/05 §3); memory `none` sends nothing out;
# - the models catalog: memory on, with at least one slot open;
# - `door.github`: the feedback door switched on (J-06);
# - `memory.server`: never. It is the Hindsight container Brain runs on loopback, so a remote memory server is refused
#   in every mode, whatever the consents; only the slots behind it (LLM, embeddings…) may leave, each by its own rule.
#
# Every other purpose (`update.*`, `install.runtime`, `extensions.catalog`, `extension.<name>`) has no setting yet,
# so it stays closed until the task that builds its flow adds its rule here.
class Outbound::Policy
  MEMORY_SLOTS = {
    "memory.llm" => "llm", "memory.embeddings" => "embeddings", "memory.reranker" => "reranker",
    "memory.decider" => "decider"
  }.freeze

  # The memory modes (MemorySetup::MODES) a slot may leave the machine in.
  SLOT_MODES = Hash.new(%w[ embed full ]).merge("llm" => %w[ full ]).freeze

  DOORS = { "door.github" => "feedback" }.freeze

  # Purposes that only ever reach this machine.
  LOCAL_ONLY = %w[ memory.server ].freeze

  # Nil when the call may go; otherwise the reason it may not (a key of outbound.refusals).
  def refusal_for(purpose, destination)
    if destination.local?
      nil
    elsif !destination.transport_allowed?
      :https_required
    elsif allows?(purpose)
      nil
    else
      :purpose_off
    end
  end

  def allows?(purpose)
    case purpose
    when *LOCAL_ONLY then false
    when *MEMORY_SLOTS.keys then slot_open?(MEMORY_SLOTS.fetch(purpose))
    when "memory.models_catalog" then MEMORY_SLOTS.values.any? { slot_open?(it) }
    when *DOORS.keys then DoorSetting.exists?(door: DOORS.fetch(purpose), enabled: true)
    else false
    end
  end

  private
    def slot_open?(slot)
      SLOT_MODES[slot].include?(memory_setup.mode) && memory_setup.consents[slot].present?
    end

    # With no setup saved, memory runs in its default mode (embed), as Memory::Router reads it.
    def memory_setup
      @memory_setup ||= MemorySetup.order(:id).first || MemorySetup.new
    end
end
