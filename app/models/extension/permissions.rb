# What a set of extensions may do, generated from their manifests (R3): what they read, the records they keep, the
# doors they declare, the routines they run, where they connect and the skills they bring. Summed over a chain that turns
# on together (spec/11 §5.6), so the screen never says less than the manifests do. Each line is plain words, never a
# command.
class Extension::Permissions
  # Whether a scope is of what he wrote or said to somebody, which a package is never let read without a word of his (R6). So are the records
  # of another extension that keep what an agent wrote (`narratives`): whoever reads them reads that too.
  def self.sensitive?(scope)
    area, record = scope.split(".", 2)
    Brain::Extensions::Declarative::Package::SENSITIVE.include?(area) ||
      Brain::Extensions.registry.package(area)&.types.to_a.any? { it.name == record && it.snapshot&.texts.present? }
  end

  # Scopes of the Core and of other extensions, by their names.
  def self.names_of(scopes) = new([]).labels(scopes)

  # Where it puts a button of its own, by the pages' names (PageActs).
  def self.places_of(pages) = pages.map { I18n.t(it, scope: "extensions.permissions.places") }.to_sentence

  def initialize(manifests)
    @manifests = manifests
    @names = manifests.map(&:name)
  end

  def lines
    lines = [ sensitive, reads, records, buttons, doors, routines, connections, skills ].compact
    lines.any? ? lines : [ t(:nothing) ]
  end

  # The texts it brings for his agents to follow, by name; nil when it brings none.
  def skills
    names = Extension::Skills.of(@names).flat_map(&:prompts).map(&:name)
    t(:skills, count: names.size, names: names.to_sentence) if names.any?
  end

  # What a package says it reads of what he wrote or said to somebody, first and by itself (R6); nil when none does.
  def sensitive
    t(:sensitive, scopes: labels(sensitive_scopes)) if sensitive_scopes.any?
  end

  # Whether one reaches a host of its own (R4), which is asked of him apart.
  def network? = @manifests.any? { it.egress.any? }

  def labels(scopes) = scopes.map { scope_label(it) }.uniq.to_sentence

  private
    def reads
      scopes = @manifests.flat_map(&:reads).uniq - sensitive_scopes
      t(:reads, scopes: labels(scopes)) if scopes.any?
    end

    def sensitive_scopes
      packages = @manifests.select { Brain::Extensions.registry.packages.key?(it.name) }
      packages.flat_map(&:reads).uniq.select { self.class.sensitive?(it) }
    end

    # A scope of the Core (`tasks`, `planning.read`) by its name, or another extension's records (`processes.process`)
    # by that extension's title.
    def scope_label(scope)
      area, _ = scope.split(".", 2)

      if (other = Brain::Extensions.registry.manifest(area))
        t(:records_of, title: other.title || area)
      else
        I18n.t(area, scope: "extensions.permissions.scopes", default: scope)
      end
    end

    def records
      prefixes = Brain::Extensions.registry.entries(:record_type).select { @names.include?(it.extension) }.map { "#{it.attributes[:prefix]}-" }
      t(:records, prefixes: prefixes.to_sentence) if prefixes.any?
    end

    def buttons
      pages = @manifests.filter_map { Brain::Extensions.registry.package(it.name) }.flat_map { it.pages.keys }.uniq
      t(:buttons, where: self.class.places_of(pages)) if pages.any?
    end

    def doors
      doors = @manifests.flat_map { it.doors.keys }.map { DoorSetting.new(door: it) }
      # One yes of his may stand for many sends (J-05): said here, before he turns it on, and asked for on its own later.
      t(doors.any?(&:one_yes?) ? :doors_with_one_yes : :doors, doors: doors.map(&:title).to_sentence) if doors.any?
    end

    def routines
      count = @manifests.sum { it.routines.size }
      t(:routines, count:) if count.positive?
    end

    # The hosts it reaches itself (egress) and the Core's connections it uses (Outbound purposes), as Privacidade names
    # them.
    def connections
      places = @manifests.flat_map(&:egress) + @manifests.flat_map(&:outbound).map { I18n.t(it, scope: "configurations.privacy.show.purposes", default: it) }
      t(:connections, places: places.uniq.to_sentence) if places.any?
    end

    def t(key, **)
      I18n.t(key, scope: "extensions.permissions", **)
    end
end
