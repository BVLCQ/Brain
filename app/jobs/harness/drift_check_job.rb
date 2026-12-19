# The daily drift check (config/recurring.yml, spec/07 §6): Saúde's checks run once a day, so every connected agent is
# read back from its home (Harness::Drifting) even on a day the owner never opens Saúde, and the run is the one the page,
# Visão geral, the CLI and MCP read next (Health::Report). It only reads, as the system; what to do about a drift is the
# owner's, on Agentes.
class Harness::DriftCheckJob < ApplicationJob
  queue_as :background

  def perform
    Current.set(presence: "system") { Health::Report.run }
  end
end
