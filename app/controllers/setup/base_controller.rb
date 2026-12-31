# A step of the setup wizard on screen, in the wizard's own frame (layouts/setup), outside the shell. Its pages answer the
# owner's session alone. An agent has the commands of what a step writes, and none for who the owner is (ADR-0031).
class Setup::BaseController < ApplicationController
  # The step he saw last, in his session: where "Sair e continuar depois" comes back to.
  LAST_STEP = "setup_step".freeze

  layout "setup"

  private
    # `form` is what he sent and was refused, to show it again as he typed it.
    def load_step(step, form: nil)
      @step = step
      @lines = @setup.lines

      case step.key
      when "inicio" then load_beginnings
      when "voce" then load_week(form)
      when "sobre" then load_answers(form)
      when "agente" then load_agents
      when "extensoes" then @choices = form || Setup::ExtensionChoices.new
      when "conectores" then load_sources(form)
      when "memoria" then load_memory
      when "maquina" then load_machine
      when "app" then @browser = BrowserName.of(request)
      when "planejamento" then load_plan(form)
      when "pronto" then @summary = Setup::Summary.new(@setup)
      end
    end

    # Where Continuar and Pular go from a step.
    def onward_path(step)
      @setup.after(step)&.path || root_path
    end

    # The way to begin that Continuar takes: the one he chose (`caminho`), or none, which is a new Brain. Ver a demo can be chosen
    # while there is no demo; once there is one, its card says where it stands and has buttons of its own.
    def load_beginnings
      @chosen = @setup.beginnings.find { it.key == params[:caminho] }
      @activation = Extension::Activation.new(@chosen.entry.extension) if @chosen
      load_demo if Demo.offered?
    end

    def load_demo
      @demo = Demo.current
      @demo_state, @demo_step = @demo&.state, @demo&.step
      @demo_available = Demo.available?
      @demo_chosen = params[:caminho] == Setup::DEMO && @demo_available && @demo_state.nil?
    end

    def load_week(introduction)
      @introduction = introduction || Setup::Introduction.current
      @shifts = Shift.ordered.to_a
      @week = @shifts.flat_map(&:stretches).group_by(&:first)
      @zone = Current.zone
    end

    def load_answers(answers)
      @answers = answers || Setup::Answers.new
      @originals = Setup::Answers.originals.with_attached_file.to_a
      @profile = Profile.order(:id).first
      @draft = Setup::Draft.last
      @agent = AutoSync.agent
      @no_agent = Harness::AgentStep.unavailable_reason
    end

    # `@goals` is what the plan has already, with all of each goal's projects and deliverables. `form` is the tree he sent, or
    # what he gave for a draft.
    def load_plan(form)
      @plan_request = form.is_a?(Setup::PlanRequest) ? form : Setup::PlanRequest.new
      @tree = form.is_a?(Setup::Tree) ? form : Setup::Tree.new
      @way = form.is_a?(Setup::Tree) ? "mao" : @plan_request.way
      load_plan_draft
      @goals = Goal.includes(projects: :deliverables).sort_by(&:code_number)
    end

    def load_plan_draft
      @asked, @plan_draft = Setup::PlanDraft.last, Setup::PlanDraft.current
      given = Setup::PlanDraft.originals
      @given, @given_digests = given.first(5), given.map(&:sha256)
      @agent = Setup::PlanDraft.agent
      @no_agent = Setup::PlanDraft.unavailable_reason
    end

    def load_sources(choices)
      @choices = choices || Setup::SourceChoices.new
      if Brain::Extensions.on?(Connections::Probe::CONNECTION)
        @connector = Setup::ConnectorCheck.new
        @findings = @connector.answer ? @connector.findings(@choices.cards.map(&:kind)) : []
      end
    end

    def load_memory
      @memory = @setup.memory
      @overview = Memory::Overview.new(setup: @memory.setup)
      @broken = Memory::Provider.broken?(Memory.provider)
      @slots = MemorySetup::Catalog.slots
      @keys_set = Credential.defined_among(@slots.map { MemorySetup.credential_key(it) })
      @diagnosis = Setup::Diagnosis.new(@memory.run).to_s if @memory.standing == :failed
    end

    def load_agents
      @agents = Setup::AgentChoice.new(params[:agente])
      @skills = Extension::Skills.offered
      @mcp_url = "#{request.base_url}/mcp"
    end

    def load_machine
      @auto_sync, shifts = AutoSync::Settings.current, Shift.ordered.to_a
      schedule = AutoSync::Schedule.new(@auto_sync, shifts)
      @day = Setup::Day.new(schedule, shifts, today: Current.today)
      @suggested_time = schedule.before_earliest_shift
      @next_round = schedule.next_round(Current.time)
      @login_start = Health::Checks.machine.login_start
      @system, @zone = Health::Checks.machine.system_name, Current.zone
      @check = Setup::MachineCheck.last
    end
end
