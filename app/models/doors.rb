# What Brain knows of a door run through the agent (spec/06 §2, ADR-0007): the runner (Doors::AgentRun) and the record
# it stores, one immutable row per run (Doors::Attempt). The door contract is the Core's; an extension declares its
# door in its manifest and this runs it, with only the door's tools, under the owner's approval of the exact payload.
module Doors
  def self.table_name_prefix
    "doors_"
  end
end
