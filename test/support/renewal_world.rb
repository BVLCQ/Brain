# A small world for the way out of a memory server too old to start (#406): one container (its image and its volumes), one store per
# pair of volumes, a Docker that is on or off, and a trouble that strikes once, at a step of the job:
#
# - `:docker_stops`: Docker goes off there, and stays off until the test turns it on;
# - `:sleeps`: the machine sleeps, so what was asked there times out, whether or not it was done;
# - `:restarts`: Brain's process ends there.
#
# `before` strikes as the step's first ask of the machine or the server arrives, `asked` at its first ask of the memory server itself,
# `written` with the version to start written down and its container not made yet, and
# `after`, `midway`, `created` at its container's making: done, but nobody heard; the old one removed and none made; or the new one
# created beside the old one, which Compose does first, and stops, removes and renames only then. Docker starts the container again by
# itself when it comes back, never one only created (`leftover`). The next `up` leaves one, as Compose's does.
class RenewalWorld
  PINNED = Memory::Runtime::Compose::PINNED_IMAGE
  OLDER = SweepMemoryRuns::OLDER_IMAGE
  SERVER = %r{\Ahttp://127\.0\.0\.1:8890/}
  OLD = "brain3-memory_brain3-hindsight-data"
  TIMED_OUT = Memory::Runtime::Machine::Result.new(ok: false, out: "", code: nil, timed_out: true)
  PROBE = "BRAIN-VERIFY"

  attr_reader :machine, :ups
  attr_accessor :docker, :old_starts, :container, :leftover, :trouble

  def initialize
    @machine = FakeRuntimeMachine.new.installed!
    @docker = @old_starts = true
    @stores = Hash.new { |stores, volume| stores[volume] = FakeHindsight.new }
    @container = { image: OLDER, volume: OLD }
    @ups = []
    machine.answers.unshift [ /./, ->(argv) { asked(argv) } ]
  end

  def alive? = docker && container.present? && (container[:image] != OLDER || old_starts)

  # The documents of his the server's store on these volumes holds, both banks.
  def held(volume = container[:volume])
    store = @stores[volume]
    (store.banks.values.flat_map { it[:documents].keys } - [ PROBE ]).size + store.knowledge_banks.values.sum(&:size)
  end

  # What the LLM read, on whichever volumes.
  def llm_reads = @stores.values.flat_map(&:llm_reads)

  def call(env)
    strike(:asked) { alive? ? @stores[container[:volume]].call(env) : raise(Errno::ECONNREFUSED) }.then { it == TIMED_OUT ? raise(Net::ReadTimeout) : it }
  end

  def models
    strike { { body: { data: [ { id: Memory::Runtime::LmStudio::MODEL } ] }.to_json } }.then { it == TIMED_OUT ? { status: 503 } : it }
  end

  private
    def asked(argv)
      line, env = argv.join(" "), machine.calls.last.env
      making = line.include?(" compose ") && line.include?(" up ")
      strike(*(%i[ midway created after ] if making), *(:written if line.include?(" context inspect "))) { answer(line, env, making:) }
    end

    def answer(line, env, making:)
      if !docker then false
      elsif making then make(env)
      elsif line.include?(" compose ") && line.include?(" ps ") then containers.map { listed(it) }.join("\n")
      elsif line.include?(" ps --all ") then [ "WARNING: aviso do Docker", *containers.map { it.values.join("\t") } ].join("\n")
      elsif line.include?(" context inspect ") then "unix:///var/run/docker.sock"
      elsif line.include?(" volume ls ") then @stores.keys.join("\n")
      else true
      end
    end

    def make(env)
      @container, @leftover = asked_for(env), nil
      @ups << container
      alive?
    end

    def asked_for(env) = { image: env["BRAIN_HINDSIGHT_IMAGE"], volume: env["BRAIN_HINDSIGHT_DATA_VOLUME"] || OLD }

    # As Docker lists them, the newest first.
    def containers = [ leftover, container ].compact

    def listed(one)
      state, health = one.equal?(leftover) ? [ "created", "" ] : [ "running", alive? ? "healthy" : "unhealthy" ]
      %({"Service":"hindsight","Image":"#{one[:image]}","State":"#{state}","Health":"#{health}"})
    end

    # The trouble, once, where it was asked for; otherwise what was asked.
    def strike(*points)
      return yield unless trouble && trouble[:step] == Run.where(kind: "memory_renew").last&.steps&.find(&:running?)&.key
      return yield unless [ :before, *points ].include?(trouble[:at])

      kind, at, @trouble = trouble[:kind], trouble[:at], nil
      yield if at == :after
      @container = nil if at == :midway
      @leftover = asked_for(machine.calls.last.env) if at == :created
      case kind
      when :docker_stops then (@docker = false).then { at.in?(%i[ before asked written ]) ? yield : false }
      when :sleeps then TIMED_OUT
      when :restarts then raise Interrupt
      end
    end
end
