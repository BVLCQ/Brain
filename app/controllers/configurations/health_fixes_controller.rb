# One check's fix, the button on its card (B-07). The owner's act (Health::Fix): its event lands in Atividade, with its
# undo when it has one. An agent relaying him runs one marked safe; the others are his, on the card that says what they do
# (Health::Report#fix).
class Configurations::HealthFixesController < Configurations::BaseController
  include AnswersWithReport

  command "health.fix", on: :create, kind: :owner_act, irreversible: true, ui: true, params: {}, example: {}

  def create
    report, event = Health::Report.current.fix(params[:finding_check])
    finding = report[params[:finding_check]]

    outcome = if event.nil? then "unchanged" elsif event.particulars.keys.intersect?(%w[ refused unread ]) then "partly" else "fixed" end

    answer_with report, notice: t("configurations.health.notices.#{outcome}", check: finding.title)
  end
end
