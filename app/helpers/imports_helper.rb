# The words of an import's check report (Brain2::Import::Report).
module ImportsHelper
  # Whether it matches, in one sentence, and in another that the goals were not compared, when they were not. With every record equal,
  # what differs is said to be the goals.
  def import_outcome(report)
    sentence = if report.match? && report.outcome == "differs"
      t("goals", scope: "configurations.imports.report_body.outcomes", count: report.goals_that_differ)
    else
      t(report.outcome, scope: "configurations.imports.report_body.outcomes", here: report.events_here, read: report.events_read, count: report.warnings)
    end
    report.uncompared ? "#{sentence} #{t("configurations.imports.report_body.goals_uncompared")}" : sentence
  end

  # What of Brain 2's is kept, away or on (Brain2::Aside, Brain2::Switch::Standing): "3 rotinas e o registro dele em 1 agente".
  def brain2_counts(numbers)
    numbers.map { |key, count| t(key, scope: "configurations.import_switches.standing.what", count:) }.to_sentence
  end

  # A goal's numbers on one side, or that it is not there.
  def imported_goal(numbers)
    return "–" unless numbers

    progress, health = numbers
    t("configurations.imports.report_body.goal_numbers", progress: progress ? "#{progress}%" : "–", health: t(health, scope: "planning.health.levels"))
  end
end
