# Turning an extension on and off (N-07, R14, spec/11 §5.6). On brings its chain, dependencies first; off takes its
# dependents first. Nothing is deleted: rows, settings and records stay, and an extension that comes back on catches
# up on the events it missed. Turning off is open to every presence, so the kill switch can run unattended (R15).
# Exactly one memory provider is on (spec/11 §3): turning one on turns the active one off in the same transaction.
module Extension::Switchable
  extend ActiveSupport::Concern

  included do
    # Not one of ADR-0003's owner acts: any present voice turns an extension on (spec/11 §5.6), and each of its doors
    # still asks its own consent. An unattended run never does (D-10).
    owner_acts :enabled
    brain2_words none: "Brain 2 had no extensions"
    acts :enabled, as: :fact, opposite: :disabled, withdraws: true, undo: ->(_event, prov: nil, source: nil, **) { native? ? Extension::Natives.turn_off(name, prov:, source:) : turn_off(prov:, source:) }
    acts :disabled, as: :fact, undo: ->(_event, prov: nil, source: nil, **) { Extension::Activation.new(name).refuse_unseen; turn_on(prov:, source:, skills: self.class.accepted_skills(name).values, reads: accepted_reads.to_a.map { "#{name}@#{it}" }) }
    acts :skills_accepted, as: :owner_act, irreversible: "he read the text; turning the extension off stops serving it"

    # His switch, whatever became of the extension: what turns one off reads it, a restore and Saúde among them.
    scope :switched_on, -> { where(enabled: true) }
    # The extensions that are on. A declarative one is only while its package is loaded, and a native one is not while a
    # package loaded under its name (its folder went, its row stayed): the switch is of the code he turned on, never of texts
    # that took its place.
    scope :on, -> do
      packages = Brain::Extensions.registry.packages.keys
      switched_on.where.not(kind: Extension::Native::KIND, name: packages).and(where.not(kind: "declarative").or(where(name: packages)))
    end
    scope :off, -> { where(enabled: false) }
  end

  # Each keeps the fingerprint of the skills he was shown, if any; an update keeps it only while the new version's are the same (P7-06c).
  ACCEPTS = %w[ extension_enabled extension_skills_accepted extension_updated ].freeze
  SWITCHES = %w[ extension_enabled extension_disabled extension_removed ].freeze

  class_methods do
    # Every switch of every extension, oldest first, from the events: the extension's name and whether it went on. The
    # nav registry reads the order the extensions were turned on from it (O-09).
    def switches
      Event.where(eventable_type: name, action: SWITCHES).order(:id).pluck(:action, :particulars).map do |action, particulars|
        [ particulars["extension"], action == "extension_enabled" ]
      end
    end

    # What he last accepted of the skills of the extensions `names`, by extension: the fingerprint, or nothing when there
    # was none to show him.
    def accepted_skills(names)
      Event.where(eventable_type: name, eventable_id: where(name: names).select(:id), action: ACCEPTS).order(:id).pluck(:particulars)
        .to_h { it.values_at("extension", "skills") }.compact
    end

    # The names of the extensions that are on, in the order they were last turned on; one with no switch recorded (a
    # row written on) comes after them, by name.
    def turned_on
      names = on.order(:name).pluck(:name)
      last_on = switches.each_with_index.filter_map { |(extension, on), index| [ extension, index ] if on }.to_h

      names.sort_by.with_index { |name, index| [ last_on[name] || Float::INFINITY, index ] }
    end

    # The routines of the extensions that are on, in dependency order (spec/11 §5.7): pairs of the extension's name and
    # its routine.
    def routines
      resolver.routines(on: on.pluck(:name))
    end

    # What turning on the names in `chain` turns off (spec/11 §3): when they bring a memory provider, each one that is
    # on now, with whatever is on and requires it by name, dependents first. What only needs the `memory.recall`
    # capability stays on, as the new provider meets it. Each outgoing provider with what goes off with it.
    def displaced_by(chain, on:)
      if memory_providers_among(chain).any?
        memory_providers_among(on).to_h { [ it, resolver.shutdown(it, on: on | chain) & on ] }
      else
        {}
      end
    end

    def memory_providers_among(names)
      names.select { Brain::Extensions.registry.manifest(it)&.capabilities&.include?(Brain::Extensions::MemoryProvider::CAPABILITY) }
    end
  end

  # Returns the names turned on, in order, so the screen can show the chain. `consent` names the doors of the chain the
  # owner consents to now, the first time each is asked (spec/11 §5.6); a door he consented to before comes back with
  # its extension and is not asked again (O-07). Consenting is his act alone, so nothing turns on when it is refused.
  # `skills` is what the dialog showed him of the packages' skills in the chain, by content (Extension::Skills). One that is
  # on already, and whose skills changed since he accepted them, only has them accepted. `reads` is what it showed him that they
  # read (Extension::Reads), and nil from a switch that shows nothing.
  def turn_on(prov: nil, source: nil, consent: [], skills: [], reads: nil)
    Demo.refuse_inside unless DemoContent::EXTENSIONS.include?(name) || name == Demo.previewed&.basename&.to_s
    raise Brain::Extensions::Refused.new(:native_unchecked, field: "name", extension: name) if native?
    raise Brain::Extensions::Refused.new(:not_loaded, field: "name", extension: name) unless manifest

    transaction do
      on = self.class.on.pluck(:name)
      chain = self.class.resolver.chain(name, on:)
      Extension::Catalog.refuse_removed(chain)
      changed = Extension::Skills.unread.map(&:extension) & [ name ]
      texts = refuse_unshown(chain | changed, skills)
      accept_reads(reads, prov:, source:) if on.include?(name)
      replace_memory_provider(on, chain, prov:, source:)
      installed(chain).each { it.switch_on(required_by: name, skills: texts[it.name], reads:, prov:, source:) }
      track_event :skills_accepted, prov:, source:, particulars: { extension: name, skills: texts[name] } if changed.any?
      consent_to_doors(chain, consent.map(&:to_s), prov:, source:)
      chain
    end
  end

  # Returns the names turned off, dependents first, so the screen can warn about them. `removed` is what the switch's event says
  # when the catalog removed this one (Extension::Catalog).
  def turn_off(prov: nil, source: nil, removed: {})
    transaction do
      # Its own switch goes off even when its code or its package is not there to be on.
      shutdown = self.class.resolver.shutdown(name, on: self.class.on.pluck(:name) | (enabled? ? [ name ] : []))
      installed(shutdown).each { it.switch_off(dependency: name, prov:, source:, removed: it.name == name ? removed : {}) }
      shutdown
    end
  end

  protected
    def switch_on(required_by:, prov:, source:, skills: nil, reads: nil)
      missed_after = events.where(action: "extension_disabled").maximum(:id)
      update!(enabled: true, last_error: nil)
      event = track_event :enabled, prov:, source:, particulars: { extension: name, required_by: (required_by unless required_by == name), skills:, reads: reads_taken(reads) }.compact

      if missed_after
        Memory::SetupJobs.apply_missed(after: missed_after) if self.class.memory_providers_among([ name ]).any?
        ActiveRecord.after_all_transactions_commit { catch_up((missed_after + 1)...event.id) }
      end
    end

    def switch_off(dependency:, prov:, source:, replaced_by: nil, removed: {})
      update!(enabled: false)
      track_event :disabled, prov:, source:,
        particulars: { extension: name, dependency: (dependency unless dependency == name), replaced_by:, **removed }.compact
    end

  private
    # A package's skill is a text his agents follow, so it goes on only by the owner himself, who was shown each one: no
    # agent turns it on, by itself or with his words (ADR-0030 item 8). Answers the fingerprint of what he was shown, by
    # extension, which the switch's event keeps.
    def refuse_unshown(chain, shown)
      offers = Extension::Skills.of(chain).reject(&:brain?)
      return {} if offers.empty?

      raise Brain::Error::ForbiddenPresence, I18n.t("extensions.refusals.skills_owner", extension: name) unless Current.voice == "owner"
      raise Brain::Extensions::Refused.new(:skills_unshown, field: "skills", extension: name) unless offers.all? { shown.include?(it.token) }

      offers.to_h { [ it.extension, it.token ] }
    end

    # When the chain brings a memory provider, the one that is on goes off first, with whatever requires it by name.
    def replace_memory_provider(on, chain, prov:, source:)
      incoming = self.class.memory_providers_among(chain).first

      self.class.displaced_by(chain, on:).each do |outgoing, shutdown|
        installed(shutdown).each do |extension|
          extension.switch_off(dependency: outgoing, replaced_by: (incoming if extension.name == outgoing), prov:, source:)
        end
      end
    end

    # The doors of the chain the owner consents to now: those never consented, and those whose earlier consent the
    # declaration left behind (P6-01c: a void consent is asked again, as a missing one is). Any other door is refused,
    # and a door consented to before is not touched — it comes back with its extension (O-07).
    def consent_to_doors(chain, doors, prov:, source:)
      declared = DoorSetting.declared.select { |_door, extension| chain.include?(extension) }.keys

      if (foreign = doors.find { declared.exclude?(it) })
        raise Brain::Extensions::Refused.new(:door_foreign, field: "consent", extension: name, door: foreign)
      end

      DoorSetting.of(doors.uniq).reject { it.enabled && it.consented? }.each { it.turn_on(prov:, source:) }
    end

    # The rows for these names, in their order, with this very record among them.
    def installed(names)
      rows = self.class.where(name: names).index_by(&:name).merge(name => self)
      rows.values_at(*names)
    end

    # Hands the extension, in order, the events it hears that were recorded between its last turning off and now.
    def catch_up(missed)
      registry = Brain::Extensions.registry
      Event.where(id: missed, action: registry.actions_heard_by(name)).order(:id).each do |event|
        registry.catch_up(name, event)
      end
    end
end
