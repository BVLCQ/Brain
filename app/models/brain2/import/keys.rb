# The keys of his Brain 2, as he sees them on the import's page before he says yes, and what his yes stores (P9-02, spec/09 §1): each
# by its name, whether it comes and why not. The ticket binds all of it, so a key set here meanwhile, another provider or another
# state of the file asks again. The values are read inside the act, held by nothing, and kept by MemorySetup#configure alone.
#
# A key belongs to the provider it was made for, so it comes only where his two files say the same one, and that provider is the slot's here, or where it may be chosen
# with nothing leaving: a slot today's mode does not run, whose provider he has not chosen. Choosing it is his consent (P-10), so the line says
# what would leave, and to where, once he turns on a mode that runs it. Every other choice is made in Memória.
class Brain2::Import::Keys
  # What becomes of one: `joins` and `chosen` come.
  COMES = %w[ joins chosen ].freeze

  class << self
    # Read by the owner's own press alone; nobody else asks for the names of his keys.
    def look(typed)
      refuse_others
      Brain2::Import.at(typed) { |folder| new(folder:, found: Brain2::Import.asking { it.keys(folder, hosts:) }) }
    end

    # Where each provider of the Catalog is reached, by slot and name: what the reader compares his file with.
    def hosts = MemorySetup::Catalog.slots.index_with { |slot| MemorySetup::Catalog.vendors(slot).to_h { [ it.name, it.hosts ] } }

    def refuse_others
      raise Brain::Error::ForbiddenPresence, I18n.t("imports.keys.in_person") unless Current.voice == "owner"
    end
  end

  def initialize(folder:, found:, setup: MemorySetup.current)
    @folder, @found, @setup = folder, found, setup
    @taken = Credential.defined_among(MemorySetup::Catalog.slots.map { MemorySetup.credential_key(it) })
    @usable = found["usable"].map { it.merge("becomes" => becomes(it)) }
  end

  def to_h = { "folder" => @folder, "stamp" => @found["stamp"], "keys" => @usable, "mode" => @setup.mode, **@found.slice("others", "hidden", "unread") }

  def any? = coming.any?
  def slots = coming.pluck("slot")

  # What MemorySetup#configure takes for them, with the values read now, from the file he saw. Asked inside the act, which holds the
  # write: a key or a provider set here since he was asked stops it.
  def choices
    self.class.refuse_others
    now = self.class.new(folder: @folder, found: @found)
    raise Brain::Error::Validation.new(I18n.t("imports.keys.changed"), field: "folder") unless now.to_h == to_h

    values = Brain2::Import.at(@folder) { |folder| Brain2::Import.asking { it.key_values(folder, stamp: @found["stamp"], names: coming.pluck("name")) } }
    coming.to_h { |key| [ key["slot"], (key["becomes"] == "chosen" ? provider_of(key) : {}).merge("key" => values.fetch(key["name"])) ] }
  end

  def lines
    [ say(:folder, name: @found["name"]), (say(:once) if any?), *@usable.flat_map { [ line_of(it), (say(:unsaid).under if it["becomes"].in?(COMES) && !it["said"]) ] },
      *@found["others"].flat_map { |kind, names| [ say("others.#{kind}", count: names.size), Gate::Line.join(names.map { Gate::Line.id(it) }).under ] },
      *%w[ hidden unread ].filter_map { say(it, count: @found[it]) if @found[it].positive? }, say(:intact) ].compact
  end

  private
    def coming = @usable.select { it["becomes"].in?(COMES) }

    def becomes(key)
      slot, there = key["slot"], with(key)
      if !there.vendor(slot)&.key then "not_offered"
      elsif MemorySetup.credential_key(slot).in?(@taken) then "taken"
      elsif there.vendor(slot).custom? && key["base_url"].blank? then "unaddressed"
      elsif there.invalid? then "refused"
      elsif !key["agrees"] then "unclear"
      elsif address(there, slot) == address(@setup, slot) then "joins"
      elsif @setup.runs_in_mode?(slot) || @setup.providers[slot].present? then "elsewhere"
      else "chosen"
      end
    end

    # The setup as it would be with the provider the key had: nothing is saved.
    def with(key)
      slot, choice = key["slot"], provider_of(key)
      MemorySetup.new(mode: @setup.mode, providers: { slot => choice["provider"] }, base_urls: { slot => choice["base_url"] }.compact,
        slot_models: { slot => choice["model"] }.compact)
    end

    # An address is of a provider of his own alone: Brain has each vendor's. The LLM's models are chosen per task, in Memória.
    def provider_of(key)
      own = key["provider"] == MemorySetup::Catalog::CUSTOM
      { "provider" => key["provider"], "base_url" => (key["base_url"] if own), "model" => (key["model"] unless key["slot"] == "llm") }.compact_blank
    end

    def address(setup, slot) = [ setup.provider_of(slot), setup.hosts_of(slot) ]

    def line_of(key)
      slot, there = key["slot"], with(key)
      provider = there.vendor(slot)&.custom? ? there.hosts_of(slot).to_sentence : key["provider"].to_s
      becomes = key["becomes"] == "chosen" && !there.leaves_machine?(slot) ? "chosen_here" : key["becomes"]

      say("becomes.#{becomes}", key: Gate::Line.id(key["name"]), the_slot: Gate::Line.say("memory_setup.slots_the.#{slot}"),
        of_slot: Gate::Line.say("memory_setup.slots_of.#{slot}"),
        provider: Gate::Line.id(provider), what: Gate::Line.say("memory_setup.sends.#{slot}"), hosts: Gate::Line.id(there.hosts_of(slot).to_sentence))
    end

    def say(key, **values) = Gate::Line.say("imports.keys.#{key}", **values)
end
