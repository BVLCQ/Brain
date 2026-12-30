require "test_helper"

# A run whose agent may read the owner's originals says so where it is defined (`reads_originals: true`, Run::Kind): while one is at
# work, no note it may have before it is edited (Original::NoteLocks, P3-16c). A new kind fails here until somebody says which it is,
# and one with the declaration needs nothing more.
class RunReadersTest < ActiveSupport::TestCase
  READERS = %w[ auto_sync inbox_dump question_resume setup_draft ].freeze
  # Why no agent of theirs reads an original.
  OTHERS = {
    /\Abackup\z/ => "copies files, and no agent works in it",
    /\Abrain2_import\z/ => "brings originals in, and no agent works in it",
    /\Abrain2_(switch|return)\z/ => "stops and starts the routines of a Brain 2, and no agent works in it",
    /\A(connection_probe|harness_connect|harness_test)\z/ => "asks the agent whether it answers, and hands it nothing",
    /\A(calendar|folder|page|copy|export)_send\z/ => "a door: the agent gets the approved payload and that door's tools alone",
    /\A(memory|decider)_/ => "Brain's own servers: the memory gets each note again when it changes",
    /\Asetup_machine_check\z/ => "looks at the machine",
    /\Ademo\z/ => "does nothing"
  }.freeze

  test "every kind of run says whether its agent reads the originals" do
    kinds = Run.kinds.values.reject { it.name.start_with?("test_") }
    readers, others = kinds.partition(&:reads_originals?).map { |group| group.map(&:name) }

    assert_equal READERS, readers.sort
    unsaid = others.reject { |name| OTHERS.keys.one? { it.match?(name) } }
    assert_empty unsaid, "say `reads_originals: true` in Run.define, or here why no agent of it reads an original"
  end

  # What starts an agent on a session of Brain's: where a new one is written, a kind of run is behind it.
  test "every place that hands an agent Brain's tools is behind one of those kinds" do
    starts = Dir[Rails.root.join("{app,lib,extensions}/**/*.rb")].select { File.read(it).match?(/^[^#\n]*Harness::(AgentStep\.new|Session\.run)\b/) }
      .map { it.delete_prefix("#{Rails.root}/") }.sort

    assert_equal %w[
      app/models/auto_sync/agent.rb app/models/connections/kinds.rb app/models/doors/agent_run.rb app/models/harness/agent_step.rb
      app/models/harness/kinds.rb app/models/inbox_dump.rb app/models/setup/draft.rb app/models/setup/plan_draft.rb
    ], starts
  end
end
