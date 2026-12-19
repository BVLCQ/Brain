# Writing the mental models' pages again (spec/05 §6, Brain 2's `memory models refresh`): the memory server's LLM
# writes each named model's page from the facts added since, or every `mm-` model's when none is named. An owner act, in
# full mode with the mental models on, since every page spends the owner's LLM key.
class Memory::MentalModelRefreshesController < ApplicationController
  include JsonOnly

  command "memory.models_refresh", on: :create, kind: :owner_act, irreversible: true, ui: false,
    params: { ids: { type: :strings, max_items: 50, max: 120 } },
    example: { ids: %w[ mm-proj-91 ] }

  def create
    respond_to do |format|
      format.json { @refreshed = Memory::MentalModels.new.refresh(Array(@checked_params["ids"])) }
    end
  end
end
