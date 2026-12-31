require "active_support/testing/time_helpers"

# Volume for performance work (docs/engineering/testing.md §7; P2-15, P10-04): on top of the bakery demo, `count` generated
# tasks and, around them, what somebody who opened that many has beside them: a decision for every four, a win and a processed
# document for every ten, and the people, goals, conversations, questions, portfolio and rounds of DemoContent::Scale::Around.
# Generated on demand, never committed, and never the owner's data. The same count always generates the same records.
#
# The newest RECENT are spread over every list and status, in the last 60 days. The ones before them are the years behind:
# A_DAY of them opened each day, all closed or dropped, since nobody keeps thousands of tasks open. Each is written on its own
# day, so its events are too.
class DemoContent::Scale
  include ActiveSupport::Testing::TimeHelpers

  SYLLABLES = %w[ ba be bi bo bu ca ce ci co cu da de di do du fa fe fi fo fu ga ge gi go gu la le li lo lu ma me mi mo mu
    na ne ni no nu pa pe pi po pu ra re ri ro ru sa se si so su ta te ti to tu va ve vi vo vu xa xe xi xo xu ].freeze
  VERBS = %w[ Conferir Organizar Encomendar Testar Separar Medir Registrar Limpar Ajustar Preparar ].freeze
  BATCH = 100
  RECENT = 1000
  RECENT_DAYS = 60
  A_DAY = 14

  def initialize(count)
    @count = Integer(count)
    raise ArgumentError, "the scale count is a whole number from 1" unless @count.positive?

    @random = Random.new(@count)
  end

  def create
    Current.set(**DemoContent::OWNER) do
      @today = Current.today
      around = Around.new(@count, scale: self)
      (0...@count).each_slice(BATCH) do |batch|
        around.before(batch)
        load_plan
        originals = batch.select { document?(it) }.index_with { capture(it) }
        ApplicationRecord.transaction { batch.each { create_around(it, originals[it]) } }
        around.after(batch)
      end
    end
  end

  # The day the task of this index is opened. The recent ones are in no order, as the demo's are.
  def day_of(index)
    past?(index) ? @today - RECENT_DAYS - ((@count - RECENT - index) / A_DAY) : @today - Random.new(index).rand(1..RECENT_DAYS)
  end

  def past?(index)
    index < @count - RECENT
  end

  # A word unique to the index in its first five letters, the part of a word similarity compares.
  def word(index)
    size = SYLLABLES.size
    SYLLABLES[index % size] + SYLLABLES[(index / size) % size] + SYLLABLES[(index / size / size) % size]
  end

  # What is done in the block is done at noon of that day, or now when that noon is still to come.
  def on(day, &)
    travel_to(moment_of([ day, @today ].min), &)
  end

  def moment_of(day, now: Time.current)
    [ day.in_time_zone(Current.zone) + 12.hours, now ].min
  end

  private
    def load_plan
      @projects = [ nil, *Project.order(id: :desc).limit(12).to_a.reverse ]
      @others = Person.where(owner: false).order(:id).to_a
    end

    def document?(index)
      (index % 10) == 5
    end

    # Each capture commits on its own, so its file is stored before the agent processes it (ADR-0006 §3).
    def capture(index)
      name = word(index)
      day = past?(index) ? day_of(index) : @today - (index % 60)
      on(day) do
        Original.capture(io: StringIO.new("# Nota #{name}\n\nGerada para volume (demo:scale).\n"), filename: "nota-#{name}.md",
          captured_at: day.in_time_zone(Current.zone) + 9.hours)
      end
    end

    def create_around(index, original)
      task = create_task(index)
      on(task.opened_on) do
        create_decision(index, task) if (index % 4).zero?
        create_win(index, task) if (index % 10).zero?
        write_document(index, task, original) if original
      end
    end

    # Each title has a word no other task has, so none is refused as a duplicate of another (G-08).
    def create_task(index)
      project = @projects[index % @projects.size]
      title = "#{VERBS[index % VERBS.size]} #{word(index).capitalize}"
      opened_on = day_of(index)
      due_on = (past?(index) ? opened_on + @random.rand(1..30) : @today + @random.rand(-20..40)) if @random.rand < 0.6
      ended_on = [ opened_on + @random.rand(0..10), @today ].min

      task = on(opened_on) do
        case index % 10
        when 5 then Task.open(title:, owner: @others.sample(random: @random), project:, due_on:)
        when 6 then Task.open(title:, list: "watching", project:)
        else Task.open(title:, project:, due_on:, effort: @random.rand(1..8) * 30)
        end
      end
      on(past?(index) || index % 10 == 7 ? ended_on : opened_on) { move(task, index) }
      task
    end

    def move(task, index)
      case index % 10
      when 4 then task.edit(status: "fazendo")
      when 7 then task.close(how: "feito")
      when 8 then task.drop(reason: "não faz mais sentido")
      when 9 then task.edit(status: "aguardando")
      end
      task.close(how: "feito") if past?(index) && task.open?
    end

    def create_decision(index, task)
      Decision.make title: "Decidido: #{word(index)} fica como está", decided_by: [ "voce", @others.sample(random: @random) ].uniq,
        project: task.project
    end

    def create_win(index, task)
      Win.record title: "Entregue: #{word(index)}", ref: task.project, result: "feito sem atraso"
    end

    # One in three is a meeting, which names who was there.
    def write_document(index, task, original)
      meeting = index % 3 == 2
      Current.set(**DemoContent::AGENT) do
        Artifact.write(original:, kind: meeting ? "reuniao" : "nota", title: "Nota #{word(index)}", summary: task.title, projects: [ task.project&.code ].compact,
          people: (meeting ? [ "voce", @others.sample(random: @random) ] : []), prov: "observado")
        original.process(prov: "observado", source: original.code)
      end
    end
end
