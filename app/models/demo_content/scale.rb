# Volume for performance work (docs/engineering/testing.md; P2-15, P10-04): on top of the bakery demo, `count` generated
# tasks spread over the demo's projects, lists and statuses, a decision for every four, and a win and a processed
# document for every ten. Generated on demand, never committed, and never the owner's data. The same count always
# generates the same records, dated around today.
class DemoContent::Scale
  SYLLABLES = %w[ ba be bi bo bu ca ce ci co cu da de di do du fa fe fi fo fu ga ge gi go gu la le li lo lu ma me mi mo mu
    na ne ni no nu pa pe pi po pu ra re ri ro ru sa se si so su ta te ti to tu va ve vi vo vu xa xe xi xo xu ].freeze
  VERBS = %w[ Conferir Organizar Encomendar Testar Separar Medir Registrar Limpar Ajustar Preparar ].freeze
  BATCH = 100

  def initialize(count)
    @count = Integer(count)
    raise ArgumentError, "the scale count is a whole number from 1" unless @count.positive?

    @random = Random.new(@count)
  end

  def create
    Current.set(**DemoContent::OWNER) do
      load_plan
      (0...@count).each_slice(BATCH) do |batch|
        originals = batch.select { document?(it) }.index_with { capture(it) }
        ApplicationRecord.transaction { batch.each { create_around(it, originals[it]) } }
      end
    end
  end

  private
    def load_plan
      @today = Current.today
      @projects = [ nil, *Project.order(:id).to_a ]
      @others = Person.where(owner: false).order(:id).to_a
    end

    def document?(index)
      (index % 10) == 5
    end

    # Each capture commits on its own, so its file is stored before the agent processes it (ADR-0006 §3).
    def capture(index)
      name = word(index)
      Original.capture(io: StringIO.new("# Nota #{name}\n\nGerada para volume (demo:scale).\n"), filename: "nota-#{name}.md",
        captured_at: (@today - (index % 60)).in_time_zone(Current.zone) + 9.hours)
    end

    def create_around(index, original)
      task = create_task(index)
      create_decision(index, task) if (index % 4).zero?
      create_win(index, task) if (index % 10).zero?
      write_document(index, task, original) if original
    end

    # Each title has a word no other task has, so none is refused as a duplicate of another (G-08).
    def create_task(index)
      project = @projects[index % @projects.size]
      title = "#{VERBS[index % VERBS.size]} #{word(index).capitalize}"
      due_on = @today + @random.rand(-20..40) if @random.rand < 0.6
      opened_on = @today - @random.rand(1..60)

      case index % 10
      when 5 then Task.open(title:, owner: @others.sample(random: @random), project:, due_on:, occurred_on: opened_on)
      when 6 then Task.open(title:, list: "watching", project:, occurred_on: opened_on)
      else Task.open(title:, project:, due_on:, effort: @random.rand(1..8) * 30, occurred_on: opened_on).tap { move(it, index) }
      end
    end

    def move(task, index)
      case index % 10
      when 4 then task.edit(status: "fazendo")
      when 7 then task.close(how: "feito", occurred_on: [ task.opened_on + @random.rand(0..10), @today ].min)
      when 8 then task.drop(reason: "não faz mais sentido")
      when 9 then task.edit(status: "aguardando")
      end
    end

    def create_decision(index, task)
      Decision.make title: "Decidido: #{word(index)} fica como está", decided_by: [ "voce", @others.sample(random: @random) ].uniq,
        project: task.project, occurred_on: task.opened_on
    end

    def create_win(index, task)
      Win.record title: "Entregue: #{word(index)}", ref: task.project, result: "feito sem atraso", occurred_on: task.opened_on
    end

    def write_document(index, task, original)
      Current.set(**DemoContent::AGENT) do
        Artifact.write(original:, kind: "nota", title: "Nota #{word(index)}", summary: task.title, projects: [ task.project&.code ].compact,
          prov: "observado")
        original.process(prov: "observado", source: original.code)
      end
    end

    # A word unique to the index in its first five letters, the part of a word similarity compares.
    def word(index)
      size = SYLLABLES.size
      SYLLABLES[index % size] + SYLLABLES[(index / size) % size] + SYLLABLES[(index / size / size) % size]
    end
end
