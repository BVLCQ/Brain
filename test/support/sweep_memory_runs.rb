# The sweeps that post every command's example (`CatalogParityTest` by JSON, `McpDispatchParityTest` by MCP,
# `ActivityLinesTest` in the browser) share this: the Memória screen is one live job at a time (spec/05 §7), and a
# queued job never performs in tests, so an entry that starts one would fail the next memory entry with the busy
# refusal. Under the driver's four bounds (docs/plan/checklists/P5-10.md, § P5-10b options 1): the owner's own act
# through the model's `Run#cancel`, never a delete of rows; only runs of this screen started after the id the sweep
# captured; the busy refusal keeps its own tests in real use (`MemoryScreenWritesTest`, `Memory::SetupJobsTest`); and
# the decision names every sweep that takes the helper.
#
# `memory.update`'s example (P5-10h) needs a world where there is an update to make, and each sweep gives it one
# through `an_update_to_make` before it posts the entry.
module SweepMemoryRuns
  # The image the runtime state names where there is an update to make: another digest than the pin's.
  OLDER_IMAGE = "ghcr.io/vectorize-io/hindsight@sha256:#{"b" * 64}".freeze

  # Cancels, as the owner, the screen's runs started after `started_before` (capture `Run.maximum(:id).to_i` before
  # posting the entry). Finished runs are left as they are.
  def drain_memory_runs(started_before)
    acting_as(:owner) do
      Run.where(kind: Memory::SetupJobs::KINDS).where("id > ?", started_before)
        .where.not(status: Run::STATUSES.slice(:canceled, :succeeded, :failed).values).find_each(&:cancel)
    end
  end

  # `memory.update`'s world (P5-10h): memory on with the Hindsight extension, and the fake Hindsight answering health
  # at the installed profile's port, and the runtime state naming another image than the pin, so the starter finds an
  # update and the gate opens. Idempotent, so a sweep may ask it before the entry and a test in its setup. The starter
  # asks Docker whether the server is the one written down (#406), so the refusing machine gives way to a fake one over the same data
  # folder (Saúde's scratch). The job the example starts never performs: the sweep's `drain_memory_runs` cancels it, so
  # nothing is pulled, exported or recreated on a test's machine.
  def an_update_to_make
    acting_as(:owner) do
      Extension.find_by!(name: "hindsight").update!(enabled: true)
      MemorySetup.create!(mode: "embed") unless MemorySetup.current.persisted?
    end
    if Memory::Runtime.machine.is_a?(RefusingRuntimeMachine)
      Memory::Runtime.machine = FakeRuntimeMachine.new(data_dir: Memory::Runtime.machine.data_dir).installed!
    end
    stub_request(:any, %r{\Ahttp://127\.0\.0\.1:8890/}).to_rack(FakeHindsight.new)
    Memory::Runtime.new.state.update(port: 8890, image: OLDER_IMAGE)
  end
end
