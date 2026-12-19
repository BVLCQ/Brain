# Syncing the mental models with the records (spec/05 §6, Brain 2's `memory models sync`): the catalog's models the
# memory server lacks are created, and the `mm-` models it no longer names are deleted. An owner act, in full mode with
# the mental models on.
class Memory::MentalModelSyncsController < ApplicationController
  include JsonOnly

  command "memory.models_sync", on: :create, kind: :owner_act, irreversible: true, ui: false, example: {}

  def create
    respond_to do |format|
      format.json { @result = Memory::MentalModels.new.sync }
    end
  end
end
