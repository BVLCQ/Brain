# The agent records how it applied the owner's answer (D-09; Brain 2's `ask applied`, spec/07 §4): only an agent,
# Auto-sync or the system, on a question the owner answered. Each change the agent made has its own inverse, so the
# record itself has none.
class Questions::ApplicationsController < ApplicationController
  include JsonOnly

  command "questions.applied", on: :create, kind: :fact, owner_word: :guarded, agent_only: true, irreversible: true, ui: false,
    params: { how: { type: :string, required: true, max: Question::TEXT_MAX }, **Brain::Commands::Declaration::PROVENANCE },
    example: { how: "Ligou a menção a caio-demo no artefato da reunião.", prov: "observado" }

  before_action :set_question

  def create
    @question.apply(how: params[:how], **provenance)
  end

  private
    def set_question
      @question = Question.find_by!(code: Codes.parse(params[:question_id]))
    end

    def provenance
      params.permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end
end
