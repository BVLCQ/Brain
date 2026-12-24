# The extension matrix's ambient state (spec/11 §11, P4-14): the runner (`script/extension-matrix`) hands each
# child run its configuration as `BRAIN_MATRIX_OFF` — the official extensions held OFF, comma-separated, empty
# for every one on. Each test of that run then starts with the other switches enabled, the same raw `update!`
# the suites themselves use (no chain: a configuration is a state, not an act — the suite must hold with the
# dependency off, not be forced to turn it on). The setup is registered only when the variable is set, so a
# run without the runner is exactly as it was.
module ExtensionMatrix
  extend ActiveSupport::Concern

  NAMES = if ENV.key?("BRAIN_MATRIX_OFF")
    held_off = ENV["BRAIN_MATRIX_OFF"].split(",").map(&:strip).delete_if(&:empty?)
    Brain::Extensions.registry.manifests.map(&:name).sort - held_off
  end

  included do
    setup :hold_matrix_switches if NAMES
  end

  private
    # The row the switch needs, written the first time it turns on, as `Extension.turn_on` installs the
    # officials' rows (spec/11 §5): the fixtures' fake graph predates some officials.
    def hold_matrix_switches
      ExtensionMatrix::NAMES.each do |name|
        manifest = Brain::Extensions.registry.manifest(name)
        Extension.find_or_create_by!(name: name) { it.version = manifest.version }.update!(enabled: true)
      end
    end
end
