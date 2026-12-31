# Linha do tempo (K-03, spec/04 §4; the owner's pick D of `linha`, with his change): what happened in the last 90 days
# (Timeline#past) by day, filtered by kind, then project, then person. Each filter lists only the options that still
# have an item under the filters above it (a person with no item never shows), each with how many items choosing it
# shows. A choice left with no item, because a filter above changed or an old address asked for it, falls away by
# itself, and so do the choices below it that are left with none.
class Timeline::Page
  RECORDED = %w[ win_recorded deliverable_marked decision_made task_closed ].freeze
  FACETS = %i[ kind project person ].freeze
  # The kinds of Timeline#past, in the order the kind filter lists them.
  KINDS = %w[ task_closed decision win deliverable meeting plan ].freeze

  # `value` nil is the filter's "all"; `filters` are the filters choosing the option leaves.
  Option = Data.define(:value, :label, :count, :selected, :filters)
  Facet = Data.define(:key, :options)
  Cascade = Data.define(:filters, :items, :bases)

  def initialize(kind: nil, project: nil, person: nil, timeline: Timeline.new)
    @requested = { kind:, project:, person: }.transform_values { it.to_s.presence }.compact
    @all = timeline.past
    @cascades = {}
  end

  def filters
    chosen.filters
  end

  def filtered?
    filters.any?
  end

  def items
    chosen.items
  end

  # The items by day, the newest day first.
  def days
    items.group_by(&:date).to_a
  end

  def total
    @all.size
  end

  def facets
    FACETS.map { facet(it) }
  end

  # The names of the people an item names, as the person filter lists them.
  def names_of(item)
    item.people.map { label(:person, it) }
  end

  # Which of KINDS an item is. Its own `kind` is the word a program is served.
  def kind_of(item)
    @kinds ||= KINDS.index_by { I18n.t(it, scope: "timeline.kinds") }
    @kinds[item.kind]
  end

  # The phone he did it from, by the name it has today: the last event that wrote what the item says (ADR-0035 item 10).
  def phone_of(item)
    phones[item.id]
  end

  def facet(key)
    options = [ nil, *values_in(key, chosen.bases.fetch(key)) ].map do |value|
      destination = cascade(filters.merge(key => value).compact)
      Option.new(value:, label: value && label(key, value), count: destination.items.size, selected: filters[key] == value, filters: destination.filters)
    end

    Facet.new(key:, options:)
  end

  private
    def chosen
      cascade(@requested)
    end

    # The filters applied from the top down, each only when its value still has an item under the ones above it.
    def cascade(requested)
      @cascades[requested] ||= begin
        base, filters, bases = @all, {}, {}

        FACETS.each do |key|
          bases[key] = base
          if (value = requested[key]) && values_in(key, base).include?(value)
            filters[key] = value
            base = base.select { matches?(it, key, value) }
          end
        end

        Cascade.new(filters:, items: base, bases:)
      end
    end

    def values_in(key, items)
      case key
      when :kind then KINDS.select { |kind| items.any? { kind_of(it) == kind } }
      when :project then items.filter_map(&:project).uniq.sort_by { Codes.split(it) || [ it, 0 ] }
      when :person then items.flat_map(&:people).uniq.sort_by { [ owner?(it) ? 0 : 1, Folding.fold(label(:person, it)) ] }
      end
    end

    def matches?(item, key, value)
      case key
      when :kind then kind_of(item) == value
      when :project then item.project == value
      when :person then item.people.include?(value)
      end
    end

    # A project's title and a person's name; a kind is named by the page.
    def label(key, value)
      case key
      when :project then project_titles[value]
      when :person then people.dig(value, :name) || value
      end
    end

    def owner?(slug)
      people.dig(slug, :owner)
    end

    def phones
      @phones ||= Event.where(id: Event.where(action: RECORDED, code: @all.map(&:id)).group(:code).select("MAX(id)")).where.associated(:device)
        .includes(:device).to_h { |event| [ event.code, event.device.name ] }
    end

    def project_titles
      @project_titles ||= Project.where(code: @all.filter_map(&:project).uniq).pluck(:code, :title).to_h
    end

    def people
      @people ||= Person.where(slug: @all.flat_map(&:people).uniq).pluck(:slug, :name, :owner).to_h { |slug, name, owner| [ slug, { name:, owner: } ] }
    end
end
