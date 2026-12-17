# A command's address with its params filled (spec/03 §1): the catalog's path, and for a route that names a record, the
# record, given or made once per test as the owner. The catalog's parity test and the activity's every-family test run
# each command's own example at these addresses.
module CatalogSamples
  # A path's params, for the commands whose route names a record: the params, or a call that makes the record, run as
  # the owner. The runs are those of test/fixtures/runs.yml, one per command, as each example changes its run.
  SAMPLES = {
    "actions.update" => { id: "TASK-0902" },
    "plan.add_deliverable" => { project_id: "PROJ-91" },
    "events.undo" => -> { tasks(:forno).park.then { { event_id: tasks(:forno).events.sole.id } } },
    "runs.show" => { id: 9102 }, "runs.retry" => { run_id: 9101 }, "runs.resume" => { run_id: 9103 }, "runs.cancel" => { run_id: 9104 }
  }.freeze

  private
    def path_for(entry)
      entry.path.gsub(/:(\w+)/) { sample(entry, $1) }
    end

    # The record's param, made once for the test that asks for it.
    def sample(entry, param)
      made = SAMPLES.fetch(entry.name) { flunk "#{entry.name}'s path names :#{param}: add a sample to CatalogSamples::SAMPLES" }
      (@samples ||= {})[entry.name] ||= made.respond_to?(:call) ? acting_as(:owner) { instance_exec(&made) } : made
      @samples[entry.name].fetch(param.to_sym)
    end
end
