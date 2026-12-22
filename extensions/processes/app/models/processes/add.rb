module Processes
  # The `processes.add` command's class (P3-11a), called by the Core with the checked params (spec/11 §4), as the
  # extension: the process is recorded through the model, which names the caller's voice on its event and the source an
  # agent states. Its answer is the envelope's `data`; its `code` is where the owner's page lands.
  class Add
    def self.call(params)
      process = Process.add(**params.transform_keys(&:to_sym))

      { "code" => process.code, "title" => process.title, "area" => process.area_slug, "hours_per_month" => process.hours_per_month }
    end
  end
end
