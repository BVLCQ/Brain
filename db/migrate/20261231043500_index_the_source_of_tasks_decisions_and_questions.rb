# A document's page and the list of the documents say what came out of each one, by the code each record keeps as its source
# (Original::Reading, Original::Listing), and an agent that opens a task looks among those closed or dropped of the same source
# (Task::OpenableAgain), which is why the tasks' has the status too. Without these, each of them read every task, decision and
# question there is (P10-04).
class IndexTheSourceOfTasksDecisionsAndQuestions < ActiveRecord::Migration[8.1]
  def change
    add_index :tasks, %i[ source status ]
    add_index :decisions, :source
    add_index :questions, :source
  end
end
