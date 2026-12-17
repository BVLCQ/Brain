# Configurações › Extensões, the installed list (spec/11 §9; the owner's pick B of `ext-instaladas`, cards by
# category): every official extension the release brings and every extension installed, each with its state, its
# chain, its doors' consent and its errors, every error with the control that fixes it. The officials are filed by
# their manifest's category; the community's and the local declarative ones come after them (the store that installs
# them is P7). Native local extensions are listed on Modo desenvolvedor instead.
class Extension::InstalledList
  # `immediate` says whether its switch acts at once, or opens the dialog that shows first what turning it on or off
  # does (`ext-cadeia`, `ext-desligar`).
  Card = Data.define(:name, :title, :summary, :category, :kind, :on, :turned_off_with, :requires, :enhances, :dependents,
    :doors, :errors, :waiting, :immediate) do
    def official?
      kind == "official"
    end

    def switchable?
      errors.none? { it.fix == :update }
    end
  end

  # Another extension of a card's chain, with whether it is on.
  Link = Data.define(:name, :title, :on)

  # An error in plain words, and what fixes it: turning the extension on again, Saúde, or updating Brain.
  Error = Data.define(:message, :fix)

  # `review_queue` is the shell's, when the page has one: the queue is scanned once a page.
  def initialize(review_queue: nil)
    @queue = review_queue
    # Native local extensions have Modo desenvolvedor's screen of their own (spec/11 §8), and no card here.
    @rows = Extension.where.not(kind: Extension::Native::KIND).index_by(&:name)
    natives = Extension.native.pluck(:name) | Brain::NativeExtensions.required
    @manifests = Brain::Extensions.registry.manifests.reject { natives.include?(it.name) }.index_by(&:name)
    @on = @rows.values.select(&:enabled).map(&:name)
  end

  def cards
    @cards ||= (@manifests.keys | @rows.keys).map { card_for(it) }.sort_by { [ Folding.fold(it.title), it.name ] }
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
        category: manifest&.category || "other", kind: row&.kind || "official", on: @on.include?(name),
        turned_off_with: (title_of(turned_off_with[name]) if turned_off_with[name] && @on.exclude?(name)),
        requires: links(manifest&.requires&.keys), enhances: links(manifest&.enhances&.keys),
        dependents: links(@manifests.values.select { it.requires.key?(name) }.map(&:name)),
        doors: doors.select { it.extension == name }, errors: errors_of(name, manifest, row), waiting: waiting[name].to_i,
        immediate: @on.include?(name) ? Extension::Deactivation.new(name, queue:).immediate? : Extension::Activation.new(name).immediate?)
    end

    def title_of(name)
      @manifests[name]&.title || name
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
      errors << Error.new(message: I18n.t("extensions.errors.not_loaded"), fix: :update) unless manifest
      errors << Error.new(message: row.last_error, fix: :turn_on) if row&.last_error.present? && @on.exclude?(name)
      errors + findings.fetch(name, []).map { Error.new(message: "#{it.label}: #{it.cause}", fix: :health) }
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
