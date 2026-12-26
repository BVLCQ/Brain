# A line of the tree (Setup::Tree): a goal, a project or a deliverable as he typed it, with the lines under it.
class Setup::Tree::Node
  # What a level's line holds: its texts, which of them is a date, the level under it, and the most of its lines one parent has.
  Level = Data.define(:fields, :date, :under, :max)
  LEVELS = {
    goals: Level.new(fields: %i[ title horizon why ], date: :horizon, under: :projects, max: 20),
    projects: Level.new(fields: %i[ title ], date: nil, under: :deliverables, max: 20),
    deliverables: Level.new(fields: %i[ title due ], date: :due, under: nil, max: 50)
  }.freeze
  # As long as the plan's own commands take them.
  LIMITS = { title: 300, why: 2_000, horizon: 100, due: 100 }.freeze

  class << self
    def list(level, given)
      items = given.respond_to?(:values) ? given.values : given || []
      raise ArgumentError, "#{level} is a list of lines" unless items.is_a?(Array) && items.all?(Hash)

      items.map { new(level, **it.symbolize_keys) }
    end

    def params(nodes)
      nodes.each_with_index.to_h { |node, index| [ index.to_s, node.to_params ] }
    end
  end

  attr_reader :name, :errors, :children

  def initialize(name, **given)
    @name = name
    raise ArgumentError, "#{name} holds no #{(given.keys - keys).join(", ")}" if (given.keys - keys).any?

    @texts = level.fields.index_with { text(given[it]) }
    @children = level.under ? self.class.list(level.under, given[level.under]) : []
    @errors = {}
  end

  def level = LEVELS.fetch(name)
  def title = @texts[:title]
  def [](field) = @texts.fetch(field)

  def blank? = @texts.values.all?(&:empty?) && kept.empty?
  def kept = children.reject(&:blank?)

  # The line as it was given, with those under it that are not blank.
  def given = level.under ? @texts.merge(level.under => kept.map(&:given)) : @texts

  # The level of this line and of each one under it.
  def levels = [ name, *kept.flat_map(&:levels) ]

  # Says what is wrong with it, beside each field, and with what is under it. `taken` are the titles its siblings before it
  # have, or the plan has, which it joins.
  def check(taken)
    @errors = level.fields.index_with { too_long(it) }.compact
    errors[:title] ||= title_refusal(taken)
    errors[level.date] ||= date_refusal if level.date
    errors[:children] = say("too_many.#{level.under}", max: LEVELS[level.under].max) if level.under && kept.size > LEVELS[level.under].max
    errors.compact!

    taken[Folding.fold(title)] ||= true unless title.empty?
    kept.each_with_object({}) { |child, siblings| child.check(siblings) }
  end

  def refused? = errors.any? || kept.any?(&:refused?)
  def first_refusal = errors.values.first || kept.filter_map(&:first_refusal).first

  # What the gate shows of it: a goal's as adding one alone shows them, then each project, then its deliverables by its name.
  def lines(parent = nil)
    own = case name
    when :goals then Goal.addition(title:, horizon: date, why: self[:why]).lines.then { |first, *rest| [ first, *rest.map(&:under) ] }
    when :projects then [ Gate::Line.say("setup.trees.lines.project", title:).under ]
    when :deliverables then [ deliverable_line(parent).under ]
    end
    own + kept.flat_map { it.lines(self) }
  end

  # Makes it, and what is under it, in the plan: the goal, or under the record it belongs to. Each line under a goal names the
  # goal's event (`tree`), so undoing the goal knows what was made with it.
  def plant(under = nil, reason: nil, tree: nil)
    record = case name
    when :goals then Goal.add(title:, horizon: date, why: self[:why], reason:)
    when :projects then under.add_project(title:, reason:, tree:)
    when :deliverables then under.add_deliverable(title:, due: date, tree:)
    end
    tree ||= record.events.sole.id
    kept.each { it.plant(record, reason:, tree:) }
    record
  end

  # Each date as Brain read it: what a dialog carries is what it showed, though the day turned meanwhile.
  def to_params
    @texts.to_h { |field, value| [ field.to_s, field == level.date ? date&.iso8601.to_s : value ] }
      .merge(level.under ? { level.under.to_s => self.class.params(kept) } : {})
  end

  private
    def keys = [ *level.fields, *level.under ]

    # A list or a hash where a text goes is no text of his.
    def text(value)
      raise ArgumentError, "#{name}: a field is a text" unless value.nil? || value.is_a?(String) || value.is_a?(Date)
      value.to_s.gsub("\r\n", "\n").gsub(/\A[[:space:]]+|[[:space:]]+\z/, "")
    end

    def date
      DueDate.parse(self[level.date])
    end

    def too_long(field)
      say(:too_long, max: LIMITS.fetch(field)) if self[field].length > LIMITS.fetch(field)
    end

    def title_refusal(taken)
      holder = taken[Folding.fold(title)]

      if title.empty?
        say("untitled.#{name}")
      elsif title.match?(PlanNode::LINE_BREAK)
        say(:one_line)
      elsif holder
        holder == true ? say("repeated.#{name}") : say(:standing_goal, code: holder)
      end
    end

    def date_refusal
      date
      nil
    rescue Brain::Error::Validation => refusal
      refusal.message
    end

    def deliverable_line(project)
      values = { title:, project: project.title }
      date ? Gate::Line.say("setup.trees.lines.deliverable_due", due: Gate::Line.id(date.iso8601), **values) : Gate::Line.say("setup.trees.lines.deliverable", **values)
    end

    def say(key, **)
      I18n.t("setup.trees.missing.#{key}", **)
    end
end
