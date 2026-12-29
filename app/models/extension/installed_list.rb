# Configurações › Extensões, the installed list (spec/11 §9; the owner's pick B of `ext-instaladas`, cards by
# category): every official extension the release brings and every extension installed, each with its state, its
# chain, its doors' consent and its errors, every error with the control that fixes it. The officials are filed by
# their manifest's category; the community's and the local declarative ones come after them (the store that installs
# them is P7), a package that was left out of this start among them, off and with the reason. Native local extensions are
# listed on Modo desenvolvedor instead.
class Extension::InstalledList
  # `immediate` says whether its switch acts at once, or opens the dialog that shows first what turning it on or off
  # does (`ext-cadeia`, `ext-desligar`). `doubts` are what the lint guessed at in one he has already, on or off. `network` is where his yes to its
  # own hosts stands (`allowed`, `changed` or `asked`), or nil with none, or before it was ever turned on. `origin` is where a package came
  # from, `catalog` or `local`, and nil for an official.
  # `newer` is the version the catalog had at the last reading, when it is newer than his; `place` where one of his own came from, `folder` or `git`,
  # which is read again only when he asks. `removable` is whether it has a row to remove and did not ship with Brain (Extension::Removal).
  Card = Data.define(:name, :title, :summary, :category, :kind, :on, :turned_off_with, :requires, :enhances, :dependents,
    :doors, :errors, :doubts, :waiting, :immediate, :skills, :network, :origin, :newer, :place, :removable) do
    def official?
      kind == "official"
    end

    def switchable?
      errors.none? { %i[ update package reinstall reread newer catalog ].include?(it.fix) }
    end
  end

  # Another extension of a card's chain, with whether it is on.
  Link = Data.define(:name, :title, :on)

  # An error in plain words, and what fixes it: turning the extension on again, reading its skills again (`skills`), accepting what it reads (`reads`), Saúde,
  # updating Brain, turning it off by its own switch (`turn_off`), installing it again from the catalog (`reinstall`) or from the place of his it came from (`reread`), its newer version, by the card's own button (`newer`), or what no button here can repair: the package's own folder (`package`) and the catalog's removal (`catalog`).
  Error = Data.define(:message, :fix)

  # `review_queue` is the shell's, when the page has one: the queue is scanned once a page.
  def initialize(review_queue: nil)
    @queue = review_queue
    # Native local extensions have Modo desenvolvedor's screen of their own (spec/11 §8), and no card here.
    @rows = Extension.where.not(kind: Extension::Native::KIND).index_by(&:name)
    natives = Extension.native.pluck(:name) | Brain::NativeExtensions.required
    @manifests = Brain::Extensions.registry.manifests.reject { natives.include?(it.name) }.index_by(&:name)
    @left_out = Extension::LeftOut.all(Extension.all)
    @on = Extension.on.pluck(:name)
    @unread = Extension::Skills.unread.map(&:extension)
    @removed = Extension::Catalog.removed_among(@manifests.keys | @rows.keys)
  end

  def cards
    @cards ||= (@manifests.keys | @rows.keys | @left_out.keys).map { card_for(it) }.sort_by { [ Folding.fold(it.title), it.name ] }
  end

  # The officials, by category in the categories' order.
  def officials_by_category
    cards.select(&:official?).group_by(&:category).sort_by { |category, _| Brain::Extensions::Manifest::CATEGORIES.index(category) }
  end

  def others
    cards.reject(&:official?)
  end

  private
    def card_for(name)
      manifest, row = @manifests[name], @rows[name]

      Card.new(name:, title: title_of(name), summary: manifest&.summary,
        category: manifest&.category || "other", kind: kind_of(name, row), on: @on.include?(name),
        turned_off_with: (title_of(turned_off_with[name]) if turned_off_with[name] && @on.exclude?(name)),
        requires: links(manifest&.requires&.keys), enhances: links(manifest&.enhances&.keys),
        dependents: links(@manifests.values.select { it.requires.key?(name) }.map(&:name)),
        doors: doors.select { it.extension == name }, errors: errors_of(name, manifest, row), doubts: doubts_of(name), waiting: waiting[name].to_i,
        immediate: @on.include?(name) ? Extension::Deactivation.new(name, queue:).immediate? : Extension::Activation.new(name).immediate?,
        skills: (Extension::Permissions.new([ manifest ]).skills if manifest), network: row&.network_state, origin: (row&.source == "catalog" ? "catalog" : "local" if kind_of(name, row) == "declarative"),
        newer: (row&.newer_listed if again.exclude?(name)), place: (row.place["from"] if row&.his_place?), removable: row&.kind == "declarative")
    end

    def title_of(name)
      @manifests[name]&.title || @left_out[name]&.title || name
    end

    # A package with no row yet is no official: the card says so, and marks what it says of itself.
    def kind_of(name, row)
      row&.kind || (@left_out.key?(name) || Brain::Extensions.registry.packages.key?(name) ? "declarative" : "official")
    end

    def links(names)
      names.to_a.map { Link.new(name: it, title: title_of(it), on: @on.include?(it)) }
    end

    # The dependency each extension that is off went off with, from its last switch (spec/11 §5.6).
    def turned_off_with
      @turned_off_with ||= Event.where(eventable_type: "Extension", action: "extension_disabled").order(:id).pluck(:particulars)
        .to_h { [ it["extension"], it["dependency"] ] }.compact
    end

    def doors
      @doors ||= DoorSetting.of(DoorSetting.declared.keys)
    end

    def errors_of(name, manifest, row)
      errors = []
      errors << removed(name, row) if @removed.key?(name)
      errors << not_loaded(name, row) unless manifest
      errors << Error.new(message: I18n.t("extensions.errors.skills_changed"), fix: :skills) if @unread.include?(name)
      errors << Error.new(message: I18n.t("extensions.errors.reads_changed"), fix: :reads) if @on.include?(name) && row.reads_to_accept.any?
      errors << Error.new(message: row.last_error, fix: :turn_on) if row&.last_error.present? && @on.exclude?(name)
      errors + findings.fetch(name, []).map { Error.new(message: "#{it.label}: #{it.cause}", fix: :health) }
    end

    # Still on, its switch is what fixes it: turning it off by itself failed.
    def removed(name, row)
      on = row&.enabled? || false
      Error.new(message: Extension::Catalog.words(@removed[name], on:), fix: on ? :turn_off : :catalog)
    end

    def not_loaded(name, row)
      if (left = @left_out[name]) then Error.new(message: left.message, fix: fix_of(name, row))
      else Error.new(message: I18n.t("extensions.errors.not_loaded"), fix: :update)
      end
    end

    def fix_of(name, row)
      if again.include?(name) then :reinstall
      elsif row&.his_place? then :reread
      elsif row&.newer_listed then :newer
      else :package
      end
    end

    # Those the store would install again, asked only when one is left out.
    def again = @again ||= Extension::Store.cards.select { it.again && it.installable? }.map(&:name)

    def doubts_of(name)
      Brain::Extensions.registry.packages[name]&.doubts.to_a.map(&:message)
    end

    def queue
      @queue ||= ReviewQueue.new
    end

    # The health checks of the extensions that are on that do not answer ok, by extension (Saúde lists them too).
    def findings
      @findings ||= Health::Checks.extensions.reject { it.level == "ok" }.group_by { it.check.split(".").first }
    end

    # How many Revisão items wait for each extension that is on.
    def waiting
      @waiting ||= begin
        counts = queue.counts
        Brain::Extensions.slots(:review_item_kind).group_by(&:extension).transform_values { |kinds| kinds.sum { counts[it.key].to_i } }
      end
    end
end
