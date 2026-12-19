# Reflect as a command (spec/03 `brain_memory.reflect`, spec/05 §6): the memory server's LLM answers the question from
# the memory bank, in full mode only. It only reads in Brain, for every presence; the call to the memory server is
# listed in the egress register.
class Memory::ReflectionsController < ApplicationController
  # The work is the JSON face's alone, as recall's is (Memory::RecallsController).
  include JsonOnly

  command "memory.reflect", on: :show, kind: :read, ui: false,
    params: { question: { type: :string, required: true, max: Memory::QUESTION_MAX } },
    example: { question: "por que a reforma da loja atrasou?" }

  def show
    respond_to do |format|
      format.json { @reflection = Memory::Reflection.new(params[:question]) }
    end
  end
end
