# "Pedir a proposta" (C-10): the connected agent reads what the owner gave a step of the setup and proposes from it, as one
# restricted agent step (Harness::AgentStep). The prompt asks for a proposal and nothing else; its token is any unattended
# run's, as a dump's, so it could write what such a run may, and never an act of the owner's: the profile changes only when
# he applies the proposal. Only he, in person, starts one. The run names the originals it is to read, so a retry
# reads the same.
#
# Goals e projetos has its draft in the same kind of run, one at a time with this one (Setup::PlanDraft).
module Setup::Draft
  KIND = "setup_draft"
  # The most originals one draft reads: the newest.
  ORIGINALS_MAX = 20

  class << self
    # The kind, defined when the app is prepared (config/initializers/setup_draft.rb), as InboxDump's is.
    def define
      Run.define KIND.to_sym, as: :owner_act, in_person: true, voice: :system do
        step(:agent) { |run| (run.arguments["step"] == Setup::PlanDraft.step.key ? Setup::PlanDraft : Setup::Draft).agent_step(run) }
      end
    end

    # The profile's draft, from Sobre você.
    def start_now
      originals = Setup::Answers.originals.pluck(:code).last(ORIGINALS_MAX)
      refuse :nothing_written if originals.empty?
      refuse :no_profile unless Profile.exists?
      start(step: "sobre", originals:)
    end

    # A step's draft from these originals. One at a time: the check and the start hold the kind's lock together.
    def start(step:, originals:, tools: nil)
      if (reason = Harness::AgentStep.unavailable_reason(tools:))
        refuse :no_agent, reason:
      end

      Run::Lock.hold_kind(KIND) do
        refuse :running if Run.at_work(KIND)
        Run.start(KIND.to_sym, arguments: { step:, originals: })
      end
    end

    def last(step = "sobre")
      Run.includes(:steps).where(kind: KIND).where("json_extract(arguments, '$.step') = ?", step).order(id: :desc).first
    end

    # An agent that exits cleanly has not necessarily proposed anything: the step ends well only on a proposal signed by
    # its own token, in this attempt: an earlier one's may have been discarded since.
    def agent_step(run)
      step = Harness::AgentStep.new(run, scope: "setup.drafts")
      before = Event.maximum(:id).to_i

      step.perform(prompt(run)) do
        proposed = Event.exists?(action: "profile_proposed", actor_name: step.signer, id: before.succ..)
        proposed ? I18n.t("setup.drafts.done") : raise(Run::Warning, I18n.t("setup.drafts.nothing_proposed"))
      end
    end

    # The rules are the prompt `profile`, which the agent asks of Brain's MCP server, as a dump asks for its own.
    def prompt(run)
      I18n.t("setup.drafts.prompt", originals: run.arguments.fetch("originals").to_sentence, run: run.code)
    end

    private
      def refuse(key, **)
        raise Brain::Error::Validation.new(I18n.t(key, scope: "setup.drafts.refusals", **), field: "run")
      end
  end
end
