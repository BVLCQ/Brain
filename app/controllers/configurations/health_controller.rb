# Saúde (B-07, spec/08 §6; the owner's pick D of `cfg-saude`): what asks for a fix in cards, with its button, and the
# rest folded in one line. Its JSON face is the one `brain health --json` and `brain_health` read, so an agent's token
# with the read scope reads it too; every fix stays the owner's (Health::Fix).
class Configurations::HealthController < Configurations::BaseController
  command "health.checks", on: :show, kind: :read, example: {}, ui: true

  def show
    @report = Health::Report.current
  end
end
