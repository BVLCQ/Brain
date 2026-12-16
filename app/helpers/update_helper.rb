# Atualização's live job: the steps in the order they happen with their state, and the signature the page's poll compares
# to the server's, so the page redraws when a step resolves.
module UpdateHelper
  STEP_MARKS = { "done" => "✓", "failed" => "✗", "running" => nil, "pending" => nil }.freeze

  def update_signature(job)
    return "none" unless job

    [ job["id"], job["status"], *job.fetch("steps", {}).values.map { it["state"] } ].join("-")
  end

  # The steps as the page lists them: [name, state] for each, or nothing when no job has run.
  def update_steps(job)
    return [] unless job

    Brain::Updater::Job::STEPS.map { [ it, job.dig("steps", it, "state") || "pending" ] }
  end
end
