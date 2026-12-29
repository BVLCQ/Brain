# "Checar de novo": every check runs again now, and Saúde shows the new run.
class Configurations::HealthChecksController < Configurations::BaseController
  include AnswersWithReport

  command "health.recheck", on: :create, kind: :fact, owner_word: "only looks: the checks change nothing", irreversible: true, ui: true, params: {}, example: {}

  def create
    answer_with Health::Report.run, notice: t("configurations.health.notices.checked")
  end
end
