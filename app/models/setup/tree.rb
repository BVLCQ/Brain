# Objetivos e projetos, as one tree (B-13, D-04): goals, the projects of each and the deliverables of each project, from any
# source, the owner's editor or a draft. It says what is wrong beside each line, shows itself as the lines of one
# structural gate, and becomes the plan whole or not at all (ADR-0031, "one structural approval"). Its lines hold what he
# gives a goal, a project and a deliverable, and nothing the model computes: another key is refused.
class Setup::Tree
  # As many lines as he can read in the gate before he approves them.
  LINES_MAX = 200

  # The tasks its creation closed.
  attr_reader :goals, :errors, :closed

  def self.step = Setup::CORE.find { it.key == "planejamento" }

  # `goals` is a list of goals, or the form's own hash of them by position; so is each `projects` and `deliverables`.
  def initialize(goals: nil)
    @goals = Node.list(:goals, goals)
    @errors, @closed = {}, []
  end

  def blank? = kept.empty?

  # This tree with more goals after its own, each line as it was typed.
  def with(goals)
    self.class.new(goals: kept.map(&:given) + goals)
  end

  # The goals with something in them: a line left blank, with nothing under it, is left out.
  def kept = goals.reject(&:blank?)

  # Whether it may become the plan as the plan stands now, past what the request had read of it.
  def valid?
    kept.each_with_object(standing_titles) { |goal, taken| goal.check(taken) }
    @errors = refusals
    errors.empty? && kept.none?(&:refused?)
  end

  # What the gate shows and its ticket binds: every line, each date as Brain read it.
  def plan
    Gate::Plan.new(lines: [ Gate::Line.join(counts.map { |level, count| Gate::Line.say("setup.trees.counts.#{level}", count:) }), *kept.flat_map(&:lines) ])
  end

  # How many lines of each level there are, the levels with none left out.
  def counts
    kept.flat_map(&:levels).tally
  end

  # Makes all of it in one transaction, behind the structural gate, each goal and project with its PlanChange and this
  # reason, and closes the task that skipping the step had left. Answers the goals.
  def create(reason: nil)
    PlanChange.gate("goal_added")

    ApplicationRecord.transaction do
      raise Brain::Error::Validation.new(first_refusal, field: "tree") unless valid?

      kept.map { it.plant(reason:) }.tap { @closed = Setup::Skip.new(self.class.step).settle }
    end
  end

  # As the form sends it, so a gate's dialog can carry it and send it again.
  def to_params
    { "goals" => Node.params(kept) }
  end

  private
    # The titles a new goal may not repeat, each with what holds it: those of the goals that are not finished.
    def standing_titles
      Goal.uncached do
        Goal.where.not(status: "finalizado").pluck(:title, :code).to_h { |title, code| [ Folding.fold(title), code ] }
      end
    end

    def refusals
      lines = counts.values.sum
      { nothing: (say(:nothing) if blank?), lines: (say(:too_many_lines, max: LINES_MAX, count: lines) if lines > LINES_MAX),
        goals: (say("too_many.goals", max: Node::LEVELS[:goals].max) if kept.size > Node::LEVELS[:goals].max) }.compact
    end

    def first_refusal
      errors.values.first || kept.filter_map(&:first_refusal).first
    end

    def say(key, **)
      I18n.t("setup.trees.missing.#{key}", **)
    end
end
