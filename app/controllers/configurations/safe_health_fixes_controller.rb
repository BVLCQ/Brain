# "Corrigir tudo o que é seguro" (spec/08 §6): the fixes marked safe of the checks that ask for one, and never another.
class Configurations::SafeHealthFixesController < Configurations::BaseController
  include AnswersWithReport

  command "health.fix_safe", on: :create, kind: :owner_act, irreversible: true, ui: true, params: {}, example: {}

  def create
    report, fixed, refused = Health::Report.current.fix_safe
    said = { safe_fixed: fixed, safe_refused: refused }.filter_map do |words, checks|
      t("configurations.health.notices.#{words}", count: checks.size, checks: checks.map { report[it].title }.to_sentence) if checks.any?
    end

    answer_with report, (refused.any? ? :alert : :notice) => said.join(" ").presence || t("configurations.health.notices.safe_none")
  end
end
