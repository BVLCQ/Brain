# The dossier as a command (spec/03 `brain_memory.dossier`, spec/05 §6): "onde estamos com X", for a person, a goal, a
# project or a decision, built from the records with the memory bank's excerpts while memory is on. It only reads.
class Memory::DossiersController < ApplicationController
  command "memory.dossier", on: :show, kind: :read, ui: false,
    params: { ref: { type: :string, required: true, max: 200 } },
    example: { ref: "marina-demo" }

  # The work is the JSON face's alone, as recall's is (Memory::RecallsController).
  before_action { raise ActionController::UnknownFormat unless request.format.json? }

  def show
    respond_to do |format|
      format.json { @dossier = Memory::Dossier.new(params[:ref]) }
    end
  end
end
