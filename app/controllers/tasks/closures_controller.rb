# Concluir (d) and Chegou (spec/04 §4, E-forms-map row 14; Brain 2's `action close`): the dialog over the task's page that
# asks how it went and with what outcome, and the close itself (Task::Closeable). It is an autonomous change (ADR-0003,
# class 2): the owner and an agent relaying him close; an agent alone or an unattended run only on a hard signal it names
# (`signal`, recorded with the close in one transaction, D-01), so here it meets the gate without one.
#
# The rich close (D-02) is the agent's: the documents that show it, and the win with its impact. None of these is a field
# of the owner's dialog. Its inverse is reopening, which asks why.
class Tasks::ClosuresController < ApplicationController
  include TaskScoped
  include Formable

  phone_pages :new

  command "actions.close", on: :create, kind: :autonomous, phone: %i[ how outcome ], owner_word: :guarded, inverse: "actions.reopen", scope: :task, ui: true,
    params: { how: { type: :string, max: 500, input: :text }, outcome: { type: :string, max: 2_000, input: :textarea },
      documents: { type: :strings, code: true, max_items: Task::Closeable::DOCUMENTS_MAX, max: 100, input: :none },
      win: { type: :string, max: WinsController::FIELDS.dig(:title, :max), input: :none }, impact: { type: :string, max: 2_000, input: :none } }
      .merge(Evidence::PARAMS, Brain::Commands::Declaration::PROVENANCE),
    example: { how: "conferido com o Heitor-demo", outcome: "forno pronto para o Natal" }

  def new
    show_form close_form
  end

  def create
    given = submitted(:create)
    Evidence.recording(Evidence.signal_in(given), **provenance) do |evidence|
      @task.close(how: given[:how].to_s.strip.presence, outcome: given[:outcome].to_s.strip.presence, evidence:,
        documents: given[:documents] || [], win: given[:win].to_s.strip.presence, impact: given[:impact].to_s.strip.presence, **provenance)
    end

    respond_to do |format|
      format.html { redirect_to task_path(@task), status: :see_other, notice: t("tasks.acts.closed", code: @task.code) }
      format.json do
        @summary = t("tasks.acts.closed", code: @task.code)
        render "tasks/act", layout: "command"
      end
    end
  end

  private
    def close_form(values: {})
      form_for(:create, url: task_closure_path(@task), values:, back: task_path(@task), title_values: { code: @task.code })
    end

    def render_page(status)
      @page = Task::Page.new(@task.code)
      render "tasks/show", status:
    end

    def refused_form(error)
      @task || set_task # a refusal of the params comes before it is loaded (Commandable)
      close_form(values: submitted(:create)).refused(error)
    end
end
