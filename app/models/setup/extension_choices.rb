# O que você quer usar, answered (N-09, U7): the official extensions, and the ones he ticked turned on together, each with
# what it requires, all of them or none. The page ticks the chain as he does; here it is worked out again from the manifests,
# whatever was sent. What asks more of him than a tick has its own dialog, as on Extensões (a memory provider that takes another's
# place, a package's text to read, Q-74, Q-75), and so does turning one off (Q-63): neither happens here.
#
# His answer is on record (`setup_extensions_chosen`), with nothing chosen too: that is how the step knows a first visit,
# when Hindsight and the agent's sources come ticked, from a later one, which ticks nothing. Its undo turns off what it turned on.
class Setup::ExtensionChoices
  # Importing from Brain 2 is a way to begin, which Boas-vindas offers, and no tool to choose here.
  ELSEWHERE = %w[ install ].freeze

  CHOSEN, TAKEN_BACK = "setup_extensions_chosen", "setup_extensions_taken_back"
  ACTS = {
    CHOSEN => Eventable::Act.new(kind: "owner_act", undo: ->(event, **) { take_back(event) }),
    TAKEN_BACK => Eventable::Act.new(kind: "fact")
  }.freeze

  # `requires` is what turns on with it; `asks` says it goes on by its own dialog; `refusal` is why it cannot.
  Card = Data.define(:name, :title, :summary, :category, :on, :suggested, :ticked, :requires, :closed_doors, :restored_doors, :asks, :refusal) do
    def tickable? = !on && !asks && refusal.nil?
  end

  class << self
    # Its events' declarations, as Eventable's act_of answers for a model.
    def act_of(action) = ACTS[action.to_s]

    # Whether he answered this step before, taken back or not.
    def answered? = Event.exists?(eventable_type: name, action: CHOSEN)

    def record(action, **particulars)
      Autonomy::Policy.authorize(ACTS.fetch(action).kind, action:)
      prov, source = Eventable::DEFAULT_PROVENANCE.fetch(Current.voice, Eventable::DEFAULT_PROVENANCE["system"])
      Event.create! action:, eventable_type: name, particulars:, prov:, source:, occurred_on: Current.today, undoes_event: Current.undoing,
        presence: Current.presence, actor_kind: Current.actor_kind, actor_name: Current.actor_name, quote: Current.quote
    end

    # What an answer records: what it turned on, and beside it what he ticked, which another tab may have turned on first.
    def particulars_of(turned_on, ticked: [])
      { extensions: turned_on, ticked:, titles: (ticked | turned_on).map { title_of(it) } }.compact_blank
    end

    def title_of(name)
      Brain::Extensions.registry.manifest(name)&.title || name
    end

    private
      # Each switch of the choice that still stands is undone as its own, the newest first. One he turned off since, or off
      # and on again, is his later word and stays, and so does one that something he turned on later requires.
      def take_back(event)
        switches = Event.where(eventable_type: "Extension", action: "extension_enabled", id: event.id.succ..).order(:id).to_a
        mine = event.particulars["extensions"].to_a.filter_map { |name| switches.find { it.particulars["extension"] == name } }
        mine.sort_by(&:id).reverse_each { it.undo if it.undoable? && !required?(it.particulars["extension"]) }
        record TAKEN_BACK, **particulars_of(event.particulars["extensions"].to_a)
      end

      def required?(name)
        Brain::Extensions::Resolver.new(Brain::Extensions.registry.manifests).shutdown(name, on: Extension.uncached { Extension.on.pluck(:name) }).many?
      end
  end

  attr_reader :error, :turned_on, :restored_doors

  # `names` are the ones he ticked; nil is the page as it opens.
  def initialize(names = nil)
    @names = names&.map(&:to_s)&.compact_blank&.uniq
    @turned_on, @restored_doors = [], []
  end

  def cards
    @cards ||= officials.map { card(it) }
  end

  def ticked = cards.count { it.on || it.ticked }

  # Whether it was done: what he ticked is on, with what it requires. When one of them refuses, none is.
  def save
    Extension.uncached { Extension.transaction { turn_on } }
    true
  rescue Brain::Error => refusal
    @turned_on, @restored_doors = [], []
    @error = refusal.message
    false
  end

  delegate :title_of, to: :class

  private
    # The official extensions of this release, by category, in the categories' order.
    def officials
      @officials ||= registry.manifests.reject { others.include?(it.name) || ELSEWHERE.include?(it.category) }
        .sort_by { [ Brain::Extensions::Manifest::CATEGORIES.index(it.category), title_of(it.name).downcase, it.name ] }
    end

    # The packages and the native ones, which came from somewhere else than Brain.
    def others
      @others ||= registry.packages.keys | Extension.where.not(kind: "official").pluck(:name) | Brain::NativeExtensions.required
    end

    def card(manifest)
      activation = Extension::Activation.new(manifest.name)
      suggested = suggested?(manifest)
      asks = asks?(activation)

      Card.new(name: manifest.name, title: title_of(manifest.name), summary: manifest.summary, category: manifest.category,
        on: activation.on?, suggested:, ticked: activation.refusal.nil? && !activation.on? && !asks && ticked?(manifest.name, suggested),
        requires: activation.turning_on - [ manifest.name ], closed_doors: activation.asked_doors.map(&:title),
        restored_doors: activation.restored_doors.map(&:title), asks:, refusal: activation.refusal)
    end

    # The memory, and the sources his agent reads (N-09). One with a routine of its own, as Repositórios git, Brain reads itself.
    def suggested?(manifest)
      manifest.category == "memory" || (manifest.category == "sources" && manifest.routines.none?)
    end

    # What he ticked; on his first visit, what is suggested and he never turned on nor off.
    def ticked?(name, suggested)
      @names ? @names.include?(name) : suggested && !self.class.answered? && !Extension.exists?(name:)
    end

    # A chain that turns a memory provider off, or that brings what is not Brain's, whose text he reads first.
    def asks?(activation)
      activation.turning_off.any? || activation.turning_on.intersect?(others)
    end

    def turn_on
      refuse :unknown if (@names - officials.map(&:name)).any?

      resolver = Brain::Extensions::Resolver.new(registry.manifests)
      on = Extension.on.pluck(:name)
      chain = @names.reduce([]) { |chain, name| chain | resolver.chain(name, on: on | chain) }
      chosen = resolver.order(chain)
      return if chosen.empty? && self.class.answered?

      self.class.record CHOSEN, **self.class.particulars_of(chosen, ticked: @names)
      (chosen & @names).each { switch_on(it) }
    end

    # Asked of each as the ones before it left things: two memory providers ticked together are one in the other's place.
    def switch_on(name)
      activation = Extension::Activation.new(name)
      refuse :asks, title: activation.title if asks?(activation)

      restored = activation.restored_doors
      @turned_on += Extension.turn_on(name)
      @restored_doors += restored
    end

    def refuse(key, **)
      raise Brain::Error::Validation.new(I18n.t(key, scope: "setup.extension_choices.refusals", **), field: "extensions")
    end

    def registry = Brain::Extensions.registry
end
