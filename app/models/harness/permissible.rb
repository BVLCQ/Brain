# The allow rules the owner granted a connected agent (D-09, spec/07 §4): kept in the harness's rules file
# (Harness::RulesFile), each born from a `permissao` question Brain recorded from a denied permission, and judged again
# each time it is read. A restricted run (Harness::Restriction) puts them in the agent's allow-list. The events are the
# question's: its answer grants a rule, its retraction takes it back.
module Harness::Permissible
  extend ActiveSupport::Concern

  def rules_file
    Harness::RulesFile.new(slug:, home: Harness.machine.home)
  end

  # The rules the agent holds, judged; a file changed by hand grants nothing it should not.
  def allow_rules
    rules_file.read
  end
end
