# The consent's fingerprint (P6-01b, the P4-12 hand-off, spec/11 §4): a door's consent carries the fingerprint of the
# declaration that stood when it was given, so an extension update that changes a door's `via`, `tools` or `approval`
# cannot run under the old consent. The wiring lands with the door runner's round (P6-01b); the column ships first.
class AddDeclarationFingerprintToDoorSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :door_settings, :declaration_fingerprint, :string
  end
end
