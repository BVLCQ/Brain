# Memória in the setup, on a computer that is not this one (FakeRuntimeMachine), with the memory server a fake one that answers
# while `@hindsight_up`: nothing is installed, started or asked for here.
module SetupMemory
  extend ActiveSupport::Concern

  PATH = "/configuracao/memoria"
  IMAGE = Memory::Runtime::Compose::PINNED_IMAGE
  HEALTHY = %({"Service":"hindsight","Image":"#{Memory::Runtime::Compose::PINNED_IMAGE}","State":"running","Health":"healthy"})

  # This server alone: the fake's own address is every port here, the browser driver's included.
  SERVER = %r{\Ahttp://127\.0\.0\.1:8890/}

  included do
    setup do
      extensions(:hindsight).update!(enabled: true)
      Memory::Runtime.machine = @memory_machine = FakeRuntimeMachine.new.installed!
      @memory_machine.answer(/ compose .* ps /, HEALTHY)
      hindsight, @hindsight_up = FakeHindsight.new, true
      answer = ->(env) { @hindsight_up ? hindsight.call(env) : [ 503, {}, [ "" ] ] }
      stub_request(:any, SERVER).to_rack(answer)
      stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return(status: 200, body: { data: [ { id: Memory::Runtime::LmStudio::MODEL } ] }.to_json)
    end

    teardown do
      Memory::Runtime.machine = RefusingRuntimeMachine.new
      FileUtils.rm_rf(@memory_machine.data_dir)
    end
  end

  private
    def choose(mode)
      acting_as(:owner) { MemorySetup.current.configure(mode:) }
    end

    # As on an Intel Mac, for the browser's server too, which answers in threads of its own.
    def intel_mac
      here = Brain::Platform.current
      Brain::Platform.instance_variable_set(:@current, Brain::Platform.new("intel_mac"))
      yield
    ensure
      Brain::Platform.instance_variable_set(:@current, here)
    end

    # A memory job as it would be after a while: its status, and the words of the step it failed on.
    def memory_run(status, kind: :memory_install, message: I18n.t("memory.runtime.failures.runtime_stopped"))
      acting_as(:owner) { Run.start(kind) }.tap do |run|
        run.steps.first.fail_with(message) if status == :failed
        run.update_columns(status: Run::STATUSES.fetch(status), finished_at: (Time.current if status.in?(%i[ succeeded canceled ])))
        run.reload
      end
    end

    # A server started here, with what he chose by now.
    def server_started
      Memory::Runtime.new.state.update(port: 8890, image: IMAGE, made_with: [ Memory::ServerSetup.record(MemorySetup.current) ])
    end
end
