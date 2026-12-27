# The setup wizard, "Configuração" (spec/08 §4, B-13): its steps in order, and where the owner stands in them. Nothing says
# a step is done: a step is settled when the records it writes are there, so the wizard never disagrees with what
# Configurações changed meanwhile (ADR-0031 item 1).
class Setup
  # The Core's steps, in the spec's order, each listed once its page exists (N-13).
  CORE = [
    Step.new(key: "inicio", group: "voce", informs: false),
    Step.new(key: "voce", group: "voce", informs: true),
    Step.new(key: "sobre", group: "voce", informs: true),
    Step.new(key: "agente", group: "conexoes", informs: true),
    Step.new(key: "extensoes", group: "conexoes", informs: false),
    Step.new(key: "conectores", group: "conexoes", informs: true),
    Step.new(key: "memoria", group: "conexoes", informs: true),
    Step.new(key: "maquina", group: "cerebro", informs: false),
    Step.new(key: "app", group: "cerebro", informs: false),
    Step.new(key: "planejamento", group: "comecando", informs: true),
    Step.new(key: "pronto", group: "comecando", informs: false)
  ].freeze

  # Ver a demo, the last way to begin (P-17): its name in an address, which no step's key can be.
  DEMO = "ver-a-demo".freeze

  # A step and where the owner stands in it: `settled`; `skipped`, with the task that waits for him; `under_way`, while a job of
  # its runs; or `missing`. `asks` is whether it asks for what only he knows (asks?).
  Line = Data.define(:step, :standing, :task, :asks)

  class << self
    # Whether this Brain has not met its owner yet: his first run, which opens the wizard. Before P8-04a only the import and
    # the demo recorded him, so a Brain in use may not have him either. A table that cannot be read is no first run:
    # Início and Saúde still open, to say so (issue #112).
    def first_run?
      readable(false) { !Person.exists?(owner: true) }
    end

    # Whether there is work here already, his or an agent's: starting from nothing is no longer a choice (ADR-0031 item 4).
    # One row of any of these says it, and the first found ends the asking.
    def used?
      readable(true) { [ Person, Task, Goal, Decision, Win, Original ].any?(&:exists?) }
    end

    # Whether a step has this key, its extension on or off: asked of the code alone, so it needs no table.
    def known?(key)
      CORE.any? { it.key == key } || Brain::Extensions.registry.entries(:wizard_step).any? { Step.of(it).key == key }
    end

    private
      def readable(otherwise)
        yield
      rescue ActiveRecord::StatementInvalid => error
        Rails.error.report(error, handled: true, context: { setup: "read" })
        otherwise
      end
  end

  # The ways to begin that extensions bring to Boas-vindas, on or off: choosing one turns it on (ADR-0031 item 6). A Brain
  # that is there for show has none.
  def beginnings
    @beginnings ||= Demo.for_show? ? [] : Brain::Extensions.registry.entries(:wizard_step).select { it.attributes[:at] == :inicio }.map { Step.of(it) }
  end

  # Memória is there only while a memory extension is on (U7). An extension's step comes with the connections, before what is about this computer.
  def steps
    @steps ||= begin
      before, after = CORE.reject { it.key == "memoria" && !Memory.extension }.partition { it.group.in?(%w[ voce conexoes ]) }
      before.flat_map { |step| step.key == "inicio" ? [ step, *registered(:inicio) ] : [ step ] } + registered(:extensoes) + after
    end
  end

  def find(key)
    steps.find { it.key == key.to_s }
  end

  # Where to go on: the step he saw last, in this session; Boas-vindas on the first run of an empty Brain; else the first
  # step that still lacks what only he knows and was not skipped, or the last one.
  def resume(last = nil)
    find(last) || (steps.first if self.class.first_run? && !self.class.used?) || lines.find { it.standing == :missing }&.step || steps.last
  end

  # Every step, in order. A skipped one says so until its task is closed, whatever its records hold by then.
  def lines
    @lines ||= steps.map do |step|
      task = skipped[step.path]
      Line.new(step:, task:, asks: asks?(step), standing: task ? :skipped : standing_of(step))
    end
  end

  def line(step)
    lines.find { it.step == step }
  end

  def before(step)
    index = steps.index(step)
    steps[index - 1] if index.positive?
  end

  def after(step)
    steps[steps.index(step) + 1]
  end

  # The step at this address, or nil: what a task's link opens, since anyone may have written it.
  def at(address)
    steps.find { it.path == address }
  end

  # Whether a step asks for what only he knows. Conectores e fontes does while an extension that reads sources is on.
  def asks?(step)
    step.informs && (step.key != "conectores" || SourceChoices.kinds.any?)
  end

  # A step that asks nothing of the owner has nothing to be missing.
  def settled?(step)
    !asks?(step) || (step.key == "memoria" ? memory.settled? : settled_steps.fetch(step.key))
  end

  # His choice of memory, read once for the page and the list of steps.
  def memory
    @memory ||= MemoryChoice.new
  end

  private
    def registered(place)
      Brain::Extensions.slots(:wizard_step).select { it.attributes[:at] == place }.map { Step.of(it) }
    end

    def standing_of(step)
      if settled?(step) then :settled
      elsif step.key == "memoria" && memory.under_way? then :under_way
      else :missing
      end
    end

    def settled_steps
      @settled_steps ||= {
        "voce" => Person.exists?(owner: true) && Profile.exists? && Shift.exists?,
        "sobre" => Profile.where.not(about: [ nil, "" ]).exists? || Answers.originals.exists?,
        "agente" => AgentChoice.connected?,
        "conectores" => SourceChoices.any_listed?,
        "planejamento" => Goal.exists?
      }
    end

    def skipped
      @skipped ||= Skip.tasks(steps)
    end
end
