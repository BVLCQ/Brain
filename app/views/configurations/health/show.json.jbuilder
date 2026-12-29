# `brain health --json` and `brain_health` (B-07, spec/03 §4-5): the same checks as the page, inside the envelope of spec/03 §2 (layouts/command).
problems = @report.problems

json.data do
  json.checks @report.findings do |finding|
    json.check finding.check
    json.title finding.title
    json.level finding.level
    json.cause finding.cause
    json.reason finding.reason
    json.checked_at finding.checked_at.iso8601
    if (repair = finding.repair)
      json.fix { json.label repair.label; json.safe repair.safe? }
    else
      json.fix nil
    end
    json.screen health_link(finding)&.path
  end
end
json.summary @summary || (problems.any? ? t("configurations.health.show.purpose.problems", count: problems.size) : t("configurations.health.show.purpose.ok"))
