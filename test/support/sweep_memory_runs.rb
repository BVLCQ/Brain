# The sweeps that post every command's example (`CatalogParityTest` by JSON, `McpDispatchParityTest` by MCP) share
# this: the Memória screen is one live job at a time (spec/05 §7), and a queued job never performs in tests, so an
# entry that starts one would fail the next memory entry with the busy refusal. Under the driver's four bounds
# (docs/plan/checklists/P5-10.md, § P5-10b options 1): the owner's own act through the model's `Run#cancel`, never a
# delete of rows; only runs of this screen started after the id the sweep captured; the busy refusal keeps its own
# tests in real use (`MemoryScreenWritesTest`, `Memory::SetupJobsTest`); and the decision names every sweep that
# takes the helper.
module SweepMemoryRuns
  # Cancels, as the owner, the screen's runs started after `started_before` (capture `Run.maximum(:id).to_i` before
  # posting the entry). Finished runs are left as they are.
  def drain_memory_runs(started_before)
    acting_as(:owner) do
      Run.where(kind: Memory::SetupJobs::KINDS).where("id > ?", started_before)
        .where.not(status: Run::STATUSES.slice(:canceled, :succeeded, :failed).values).find_each(&:cancel)
    end
  end
end
