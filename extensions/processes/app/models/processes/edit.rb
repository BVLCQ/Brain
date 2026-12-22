module Processes
  # The `processes.update` command's class (P3-11a), named `Edit` because the Core has an Update of its own: Brain 2's
  # `process update`, an edit that sends only what changed (U11) — a key it does not send stays, a blank one clears where
  # the field may be empty, and a revision that changes nothing records nothing. Its answer names what changed, and its
  # `code` is where the owner's page lands.
  class Edit
    def self.call(params)
      process = Process.find_by_code!(params["code"])
      before = process.state
      process.revise(**params.except("code").transform_keys(&:to_sym))

      { "code" => process.code, "title" => process.title, "hours_per_month" => process.hours_per_month,
        "changed" => before.keys.select { |field| before[field] != process.state[field] }.map(&:to_s) }
    end

    # The record as its edit form opens with it (ADR-0002's P3-11a amendment): each field in the form's own names, the
    # duration as people type it; nothing for a code no process has.
    def self.form_values(params)
      return {} unless (process = Process.find_by(code: Brain::Extensions.code(params["code"])))

      { "code" => process.code, "title" => process.title, "area" => process.area_slug, "owner" => process.owner_slug, "executors" => process.executor_slugs,
        "recurrence" => process.recurrence, "per_month" => process.per_month&.to_s&.delete_suffix(".0"),
        "duration" => (Brain::Extensions.duration(process.duration_minutes) if process.duration_minutes),
        "tools" => process.tools, "io" => process.io, "pains" => process.pains }.compact
    end
  end
end
