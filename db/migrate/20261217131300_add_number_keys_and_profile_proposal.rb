class AddNumberKeysAndProfileProposal < ActiveRecord::Migration[8.1]
  def change
    # The number keys the owner set on Configurações › Atalhos (O-09): a page's key to its number, or to null for a key
    # he cleared. A page an extension registers keeps its entry while the extension is off, so the key never moves.
    add_column :preferences, :number_keys, :json, null: false, default: {}

    # The change an agent proposes to the profile (C-10), waiting for the owner to apply or discard it: the fields it
    # changes and where it came from. Null while nothing waits.
    add_column :profiles, :proposal, :json
  end
end
