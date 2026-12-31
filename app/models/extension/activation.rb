# What turning an extension on does, shown before it happens (spec/11 §5.6; the owner's pick A of `ext-cadeia`): its
# chain in the order it turns on, with what is already on; the memory provider it replaces, which goes off first with
# whatever requires it by name, and their pending Revisão items, counted (spec/11 §3, O-06); the permissions of what
# turns on, summed (R3); and each door of the chain, asked the first time and restored after (O-07). A chain of one
# that replaces nothing, asks no door, brings no package's skill, leaves the lint no doubt, reads nothing sensitive and reaches no host of its own turns on at once, from its switch.
class Extension::Activation
  # `off` marks a step that goes off before the chain turns on: the memory provider it replaces, and its dependents.
  Step = Data.define(:name, :title, :on, :off)

  attr_reader :name

  # `queue` is the Revisão queue when the caller has it already.
  def initialize(name, queue: nil)
    @name = name.to_s
    @on = Extension.on.pluck(:name)
    @queue = queue
  end

  def manifest
    registry.manifest(name)
  end

  def title
    manifest&.title || name
  end

  def on?
    @on.include?(name)
  end

  # What goes off first, dependents before the provider they require, then every extension of the chain,
  # dependencies first and this one last, each with whether it is on already.
  def steps
    @steps ||= turning_off.map { step(it, on: true, off: true) } + chain.map { step(it, on: @on.include?(it), off: false) }
  end

  # Why it cannot turn on, in the owner's words: not in this version, or a chain the resolver refuses (spec/11 §5).
  def refusal
    chain
    @refusal
  end

  def turning_on
    @turning_on ||= chain - @on
  end

  # The memory providers that are on and go off because the chain brings another, with what requires them by name, as
  # Extension#turn_on switches them off (spec/11 §3).
  def turning_off
    @turning_off ||= Extension.displaced_by(turning_on, on: @on).values.flatten.uniq
  end

  # The Revisão items of what goes off, which leave the queue and come back when it is turned on again (O-06).
  def waiting
    @waiting ||= turning_off.any? ? (@queue || ReviewQueue.new).items_of(turning_off) : []
  end

  def permissions
    summary.lines
  end

  # The doors of what turns on: those the owner is asked about now, and those he consented to before, which come back
  # as they were. A consent the declaration left behind (P6-01c: changed, or never registered) is asked about again
  # like one never given, for the earlier consent does not come back: only the owner's yes makes it stand.
  def doors
    @doors ||= DoorSetting.of(DoorSetting.declared.select { |_door, extension| turning_on.include?(extension) }.keys)
  end

  def asked_doors
    doors.reject { it.enabled && it.consented? }
  end

  def restored_doors
    doors.select { it.enabled && it.consented? }
  end

  # The skills of what turns on that are not Brain's: texts he is shown whole here, and whose fingerprint goes with his
  # Ligar (Switchable#refuse_unshown). Of one that is on already, those that changed since he accepted them.
  def skills
    @skills ||= Extension::Skills.of(turning_on).reject(&:brain?) + changed
  end

  def changed
    @changed ||= on? ? Extension::Skills.unread.select { it.extension == name } : []
  end

  # What he is shown that the packages read, which his press has back (Extension::Reads): of all that turn on, and of one that is on already.
  def reads = (turning_on | (on? ? [ name ] : [])).flat_map { Extension::Reads.tokens(it) }

  # Of one that is on, what it says it reads that he has not accepted.
  def reads_to_accept = @reads_to_accept ||= on? ? Extension.find_by!(name:).reads_to_accept : []

  # Whether one that is on has something for him to accept.
  def asks_again? = changed.any? || reads_to_accept.any?

  # What the lint guessed at in the packages that turn on, by their titles: he decides with it before him.
  def doubts
    @doubts ||= turning_on.filter_map { registry.packages[it] }.reject { it.doubts.empty? }.to_h { [ it.manifest.title, it.doubts.map(&:message) ] }
  end

  # The titles of the packages he is asked about that did not come from the catalog: nobody checked them, and he is told so again here.
  def unlisted
    @unlisted ||= out_of_catalog(turning_on | (asks_again? ? [ name ] : [])).map { title_of(it) }
  end

  # Whether turning it on moves nothing else and has no text or door for him to answer.
  def by_itself?
    refusal.nil? && turning_on.one? && turning_off.none? && asked_doors.none? && skills.none? && doubts.none?
  end

  def immediate? = by_itself? && summary.sensitive.nil? && !summary.network?

  # Turns it on for whoever speaks now, with what the dialog showed him (Switchable#turn_on). What the dialog is there to show is for
  # his eyes: with any of it, nothing turns on for another voice, his own words relayed included. A door never consented to stays closed.
  def turn_on(prov: nil, source: nil, **shown)
    Extension.transaction do
      Extension::Activation.new(name).refuse_unseen
      Extension.turn_on(name, prov:, source:, **shown)
    end
  end

  # Asked by the switch and by the undo of a turning off (Switchable), which turns on what the switch would.
  def refuse_unseen
    return if Current.voice == "owner"

    if unseen.any?
      raise Brain::Error::ForbiddenPresence, I18n.t("extensions.refusals.unseen", extension: title, what: unseen.map { I18n.t(it, scope: "extensions.refusals.unseen_what") }.to_sentence)
    end
    refuse_reopening
  end

  def title_of(other)
    registry.manifest(other)&.title || other
  end

  private
    # What of it only the dialog says, and that nobody checked a package he never turned on himself.
    def unseen
      { skills: skills.any?, sensitive: summary.sensitive.present?, network: summary.network?, routine: routine?, doubts: doubts.any?,
        unlisted: (out_of_catalog(turning_on) - turned_on_by_him).any?, replaces: turning_off.any? }.select { _2 }.keys
    end

    # A door he consented to comes back with its extension (O-07), so an agent alone does not bring it back, and one with his words needs
    # the switch of opening a door too (D-14).
    def refuse_reopening
      return if restored_doors.none?

      Autonomy::Policy.authorize_carried("settings.door_on")
      return unless Current.voice == "agent"

      raise Brain::Error::GateRequired, I18n.t("extensions.refusals.reopens_door", extension: title, doors: restored_doors.map(&:title).to_sentence, count: restored_doors.size)
    end

    # Whether a package that turns on runs something by itself in Auto-sync's round, with nobody present.
    def routine? = turning_on.any? { registry.packages[it]&.manifest&.routines.present? }

    def out_of_catalog(names)
      names & registry.packages.keys - Extension.where(source: Extension::Installable::CATALOG["from"]).pluck(:name)
    end

    # Of what turns on, what he turned on before by his own press.
    def turned_on_by_him
      Extension.where(name: turning_on, id: Event.where(eventable_type: "Extension", action: "extension_enabled", presence: "owner").select(:eventable_id)).pluck(:name)
    end

    def summary
      @summary ||= Extension::Permissions.new(turning_on.map { registry.manifest(it) })
    end

    def step(name, on:, off:)
      Step.new(name:, title: title_of(name), on:, off:)
    end

    # What it needs that is on already, and what turns on now, in the order they turn on.
    def chain
      @chain ||= if manifest
        resolver = Brain::Extensions::Resolver.new(registry.manifests)
        turning_on = resolver.chain(name, on: @on)
        Extension::Catalog.refuse_removed(turning_on)
        resolver.order(already_on(resolver) | turning_on)
      else
        @refusal = Brain::Extensions::Refused.new(:not_loaded, field: "name", extension: name).message
        []
      end
    rescue Brain::Extensions::Refused => refusal
      @refusal = refusal.message
      []
    end

    # What the chain needs that is on now: with several providers of a capability, the chain alone cannot say which.
    def already_on(resolver)
      resolver.chain(name, on: []) & @on
    rescue Brain::Extensions::Refused
      @on.include?(name) ? [ name ] : []
    end

    def registry
      Brain::Extensions.registry
    end
end
