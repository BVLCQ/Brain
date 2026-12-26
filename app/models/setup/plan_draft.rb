# The tree of goals his agent drafts from what he described or a file of his (B-13, spec/08 §4). It is a proposal: he reads it
# whole, and accepting it only adds its lines to his editor (Setup::Tree), whose gate alone writes the plan.
#
# The agent has no tool and no way to Brain: his text goes in the prompt, as data between two marks that no text can
# know, and what comes back is its answer, which Setup::PlanDraft::Answer reads. The draft waits on the run that made it
# (Run#record_draft; ADR-0031, "The agent's draft of the plan waits on its run").
class Setup::PlanDraft
  # The most characters of his that one draft reads: they go whole in a prompt (Harness::Restriction::PROMPT_MAX), or not at all.
  SOURCE_MAX = 7_000
  TOOLS = Harness::Restriction::NO_TOOLS

  class << self
    def step = Setup::Tree.step

    # What he gave the step, the newest first.
    def originals = Setup::Given.originals(step).to_a.reverse

    # A number of characters, as he reads it.
    def count(number) = ActiveSupport::NumberHelper.number_to_delimited(number, delimiter: ".")

    # Why his agent cannot draft now, or nil.
    def unavailable_reason = Harness::AgentStep.unavailable_reason(tools: TOOLS)
    def agent = Harness::AgentStep.agent(tools: TOOLS)

    # Asks his agent for the tree in one of the step's originals. He alone, in person (Setup::Draft).
    def start_now(code)
      refuse :not_given unless originals.any? { it.code == code }
      Setup::Draft.start(step: step.key, originals: [ code ], tools: TOOLS)
    end

    # The last one asked for, whatever became of it.
    def last
      Setup::Draft.last(step.key)&.then { new(it) }
    end

    # The draft there is: the newest of a run that ended well. An ask that brought none, or that he canceled, does not take it
    # away.
    def current
      drafted.where(status: Run::STATUSES[:succeeded]).order(id: :desc).first&.then { new(it) }
    end

    def drafted
      Run.where(kind: Setup::Draft::KIND).where("json_extract(arguments, '$.draft') IS NOT NULL")
    end

    # The draft he sees, by its run, while it is there.
    def find(id)
      draft = Run.find_by(id:, kind: Setup::Draft::KIND)&.then { new(it) }
      draft&.there? ? draft : refuse(:gone)
    end

    # Reads the original, asks, and keeps what the answer holds. A canceled run keeps nothing.
    def agent_step(run)
      source = Source.of(run.arguments.fetch("originals").sole)

      Harness::AgentStep.new(run, scope: "setup.plan_drafts").perform(prompt(source), tools: TOOLS) do |result|
        goals = Answer.new(result.text, source).goals
        run.with_lock { run.record_draft({ "standing" => "waiting", "goals" => goals }) unless run.canceled? }
        I18n.t("setup.plan_drafts.done")
      end
    end

    def prompt(source, seal: SecureRandom.hex(8))
      I18n.t("setup.plan_drafts.prompt", seal:, text: source.text, today: Current.today.iso8601)
    end

    private
      def refuse(key)
        raise Brain::Error::Validation.new(I18n.t(key, scope: "setup.plan_drafts.refusals"), field: "draft")
      end
  end

  attr_reader :run

  def initialize(run)
    @run = run
  end

  # Whether there is a draft to show: a run that ended well and kept one.
  def there? = run.succeeded? && run.arguments["draft"].present?

  # What he did with it last: nothing yet (`waiting`, and so again once he asks to see it), `taken` to his editor, or
  # `discarded`, which only puts it out of sight. The plan is the same in all three, so none is an event.
  def standing = run.arguments.dig("draft", "standing").inquiry
  # Whether his editor ever got its lines, whatever he did with it since.
  def taken? = run.arguments.dig("draft", "taken") == true

  def goals = run.arguments.dig("draft", "goals")
  def original = run.arguments["originals"].sole

  # The titles with this mark (Setup::PlanDraft::Answer), each once.
  def marked(mark) = titles_of(goals, mark).uniq

  # The words the run ended with when it brought no draft, or nil.
  def ending
    run.steps.first.message if run.succeeded? && run.steps.first.warned?
  end

  def stand(standing)
    run.record_draft(run.arguments["draft"].merge("standing" => standing, "taken" => taken? || standing == "taken"))
  end

  # His tree with the draft's lines after his own.
  def join(tree)
    tree.with(plain(:goals, goals))
  end

  # The plan was made: a draft he took to the editor has done its work, and goes with those before it. One he did not take
  # still waits.
  def settle
    self.class.drafted.where(id: ..run.id).find_each { it.record_draft(nil) } if taken?
  end

  private
    def titles_of(lines, mark)
      Array(lines).flat_map { |line| [ *(line["title"] if line["mark"] == mark), *titles_of(line["projects"] || line["deliverables"], mark) ] }
    end

    # The lines as the tree takes them, without what the draft says of each.
    def plain(name, lines)
      level = Setup::Tree::Node::LEVELS.fetch(name)

      lines.map do |line|
        fields = line.slice(*level.fields.map(&:to_s))
        level.under ? fields.merge(level.under.to_s => plain(level.under, line[level.under.to_s])) : fields
      end
    end
end
