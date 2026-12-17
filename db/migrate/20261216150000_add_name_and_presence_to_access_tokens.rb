# A token speaks with its own presence and signs its own events (F-04, L-02, D-10, P4-01): `presence` is `agent` for a
# harness's or a terminal's token and `unattended` for an Auto-sync run's; `name` is what the owner called it, or the
# run's label, and signs the events of a token with no harness.
class AddNameAndPresenceToAccessTokens < ActiveRecord::Migration[8.1]
  def change
    add_column :access_tokens, :name, :string, null: false, default: ""
    add_column :access_tokens, :presence, :string, null: false, default: "agent"
    add_check_constraint :access_tokens, "presence IN ('agent', 'unattended')", name: "access_tokens_presence"
  end
end
