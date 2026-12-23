# Once a day (config/recurring.yml, issue #112): every searchable record's entry compared with the record, and put right where
# they differ, by Saúde's own fix. Quiet when nothing did. An hour the computer slept through is not made up for: Saúde's check
# still counts what is out, whoever opens it.
class Search::RepairJob < ApplicationJob
  queue_as :background

  def perform
    Current.set(presence: "system") do
      Health::Report.run if Health::Fix[:search].run(Health::Checks.machine)
    rescue Brain::Error::Validation # reported by the fix, and said by Saúde
      Health::Report.run
    end
  end
end
