# Routed recall as a command (spec/03 `brain_memory.recall`, spec/05 §4): the question's parts from the records, the
# memory bank and the knowledge bank, each with its leg, label and code, or "Não consta". It only reads, in every memory
# mode, for every presence; what a question asks the memory server is listed in the egress register.
class Memory::RecallsController < ApplicationController
  command "memory.recall", on: :show, kind: :read, ui: false,
    params: { question: { type: :string, required: true, max: Memory::QUESTION_MAX } },
    example: { question: "o que está atrasado com a marina-demo?" }

  # The work is the JSON face's alone: Commandable judges a GET's params only there, so any other face, `Accept: */*`
  # included, is refused (406) before the question reaches the memory server or the egress register.
  before_action { raise ActionController::UnknownFormat unless request.format.json? }

  def show
    respond_to do |format|
      format.json { @recall = Memory::Router.new.recall(params[:question]) }
    end
  end
end
