# Conectores e fontes, answered (G-03, N-02): what his agent may read, a card for each kind that an extension that is on
# reads, and the folder of a repository, which Brain reads itself. Ticking one lists it: a source by what is read there
# and its short name, as Nova fonte does (Source.add), a repository by its folder, as Repositórios does (Repository.add), with their rules and their
# words. All of the ticked ones are listed or none, and each refusal stands beside its card.
#
# None comes ticked (Q-62 A). What he has already is shown, on Fontes or on Repositórios, which is where it changes.
class Setup::SourceChoices
  # `target` and `name` are what he typed: what is read there, and its short name, or a repository's folder. `listed` is what he
  # has of this kind already, and `wrong` the field that the error is about.
  Card = Data.define(:kind, :target, :name, :ticked, :listed, :error, :wrong) do
    delegate :key, :label, :target_hint, :sample, :extension_title, :repository?, to: :kind
  end

  class << self
    # The kinds he can list here now. A watched document is listed by the record that links to it (ADR-0019), not by a name.
    def kinds = Source::Kind.offered.reject { watched?(it) }

    # The fields a form of these may send, by kind: of the extensions that are off too, since one that went off after the page
    # was drawn is refused in words.
    def fields = Source::Kind.all.reject { watched?(it) }.to_h { [ it.key, it.repository? ? %i[ read name ] : %i[ read target name ] ] }

    # The kinds of the extensions that are off, which he may turn on, by extension.
    def off
      on = kinds.map(&:extension)
      Source::Kind.all.reject { watched?(it) || on.include?(it.extension) }.group_by(&:extension)
    end

    # Whether he has one of these already, read or switched off: the step then asks for nothing.
    def any_listed?
      Source.exists?(kind: kinds.map(&:key)) || (kinds.any?(&:repository?) && Repository.exists?)
    end

    private
      def watched?(kind) = kind.key == Source::WATCHED_KIND
  end

  # What was wrong with a kind that has no card any more, since its extension went off meanwhile.
  attr_reader :error, :added

  # `given` is what he sent, by kind; nil is the page as it opens.
  def initialize(given = nil)
    @given = given.to_h.to_h { |kind, fields| [ kind.to_s, fields.to_h.symbolize_keys ] }
    @errors, @wrong, @added = {}, {}, []
  end

  # Whether this is what he sent, shown to him again.
  def given? = @given.any?

  def cards
    @cards ||= self.class.kinds.map do |kind|
      Card.new(kind:, target: target_of(kind.key), name: name_of(kind.key), ticked: ticked?(kind.key), listed: listed(kind), error: @errors[kind.key], wrong: @wrong[kind.key])
    end
  end

  # Whether what he ticked was refused, so none of it is on the list.
  def refused? = @errors.any?

  def count = cards.sum { it.listed.size + (it.ticked ? 1 : 0) }

  # Whether one of them is read by his agent, and not by Brain.
  def by_agent? = cards.any? { !it.repository? }

  def off = self.class.off

  # What stopped with an extension that is off: his sources of its kinds, less the ones he switched off, and the repositories.
  def stopped(kinds)
    kinds.flat_map { listed(it) }.reject { it.is_a?(Source) && !it.enabled }
  end

  def agents
    @agents ||= Source::Kind.agents
  end

  # Whether it was done. When one is refused, none is listed.
  def save
    Source.transaction do
      @given.each_key { add(it) }
      raise ActiveRecord::Rollback if @errors.any?
    end
    @added = [] if @errors.any?
    @error = @errors.except(*self.class.kinds.map(&:key)).values.first
    @errors.none?
  end

  private
    def ticked?(kind) = @given.dig(kind, :read) == "1"
    def name_of(kind) = @given.dig(kind, :name).to_s
    def target_of(kind) = @given.dig(kind, :target).to_s
    def typed?(kind) = name_of(kind).present? || target_of(kind).present?

    # What he wrote or ticked for a kind whose extension went off meanwhile is refused by Source.add, a repository too.
    def add(name)
      kind = self.class.kinds.find { it.key == name }
      if ticked?(name) || (kind.nil? && typed?(name))
        @added << (kind&.repository? ? Repository.add(path: name_of(name)) : Source.add(kind: name, key: name_of(name), target: target_of(name)))
      elsif typed?(name)
        @errors[name], @wrong[name] = I18n.t("setup.source_choices.refusals.unticked"), name_of(name).present? ? "name" : "target"
      end
    rescue Brain::Error::Validation => refusal
      @errors[name], @wrong[name] = refused(kind, refusal), refusal.details[:field].to_s == "target" ? "target" : "name"
    end

    # A short name that will not do is told by this kind's own example; the rest in Fontes' or Repositórios' words, as a sentence.
    def refused(kind, refusal)
      if kind && !kind.repository? && !Source::KEY.match?(name_of(kind.key).squish)
        I18n.t("setup.source_choices.refusals.name", example: kind.target_hint.parameterize)
      else
        Form::Definition.owner_words(refusal.message).upcase_first
      end
    end

    def listed(kind)
      sources[kind.key].to_a + (kind.repository? ? repositories : [])
    end

    def sources
      @sources ||= Source.order(:kind, :key).to_a.group_by(&:kind)
    end

    def repositories
      @repositories ||= Repository.order(:path).to_a
    end
end
