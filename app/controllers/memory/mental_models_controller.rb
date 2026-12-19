# The mental models as commands (spec/03 `brain_memory`, spec/05 §6), in full mode: the catalog with what the memory
# server holds of it, and one model's page. Both only read in Brain, for every presence.
class Memory::MentalModelsController < ApplicationController
  include JsonOnly

  command "memory.models_list", on: :index, kind: :read, ui: false, example: {}
  command "memory.model_show", on: :show, kind: :read, ui: false, example: {}

  def index
    respond_to do |format|
      format.json { @models = Memory::MentalModels.new.all }
    end
  end

  def show
    respond_to do |format|
      format.json { @model = Memory::MentalModels.new.find(params[:id]) }
    end
  end
end
