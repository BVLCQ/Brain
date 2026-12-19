# Whether the owner turned mental models on (P5-07, Brain 2's `[memory] mental_models`): full mode only, and off until
# he does, because every refresh spends his LLM key.
class AddMentalModelsToMemorySetups < ActiveRecord::Migration[8.1]
  def change
    add_column :memory_setups, :mental_models, :boolean, default: false, null: false
  end
end
