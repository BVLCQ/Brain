# The writes of Saúde (B-07): each answers his page with a toast over Saúde, and an agent with the run it leaves, in the same
# words and shape as `health.checks`. A refusal is a toast on his page.
module AnswersWithReport
  extend ActiveSupport::Concern
  include RefusedOnPage

  private
    def answer_with(report, **toast)
      @report, @summary = report, toast.values.first

      respond_to do |format|
        format.html { redirect_to settings_health_path, **toast }
        format.json { render "configurations/health/show", layout: "command" }
      end
    end

    def refuse_on_page(error)
      request.format.html? ? redirect_to(settings_health_path, alert: error.message) : super
    end
end
