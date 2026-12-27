# Auto-sync's step 6 (spec/07 §5, C-09, D-10; ADR-0029 items 30 and 31): each goal he exported whose record says something else
# by now is written again where it stands on this computer. Only there: nothing goes to Drive, and a goal he never exported, whose
# export he undid, or whose folder he changed since waits for his Exportar.
class Export::Refresh
  Report = Data.define(:done, :left) do
    # What the round says of it; nil when there is no export to look after.
    def message
      return if self == NONE

      [ (I18n.t("auto_sync.steps.exports.done", codes: done.to_sentence) if done.any?),
        (I18n.t("auto_sync.steps.exports.left", goals: left.map { |code, why| "#{code} (#{why})" }.join(" · ")) if left.any?) ]
        .compact.join(" ").presence || I18n.t("auto_sync.steps.exports.same")
    end
  end
  NONE = Report.new(done: nil, left: nil)

  def self.run
    goals = Goal.where(code: Export.in_force.where(kind: "goal").select(:subject_code)).sort_by(&:code_number)
    return NONE if goals.empty?

    left = {}
    done = goals.map(&:code).select do |code|
      Export.refresh(kind: "goal", subject: code)
    rescue Export::Refused => refused
      left[code] = refused.message
      false
    rescue StandardError => error
      Rails.error.report(error, handled: true)
      left[code] = I18n.t("auto_sync.steps.exports.failed")
      false
    end
    Report.new(done:, left:)
  end
end
