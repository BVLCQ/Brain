module Brain
  module Extensions
    # The owner's tasks as an extension reads them (`reads: [tasks.read]`, P6-02b): frozen, and never written here.
    module Tasks
      # A task as an extension sees it. `status` is the one it shows (`bloqueada` while a blocker is open), and `open` is
      # false for one that is done, dropped or merged into another.
      Task = Data.define(:code, :title, :due_on, :effort_minutes, :status, :open)

      # What the owner can work on now: his own open tasks, but one that waits for somebody, is blocked, or was put off.
      def self.to_do
        ::Task.active.mine.where(parked: false).where.not(status: "aguardando").where.not(id: ::Task.blocked.select(:id)).order(:code).map { read(it) }
      end

      # Each task by its code, open or not, in one query. A code no task has is left out.
      def self.find(codes)
        found = ::Task.where(code: Array(codes).compact.uniq).to_a
        blocked = found.any? ? ::Task.blocked.where(id: found.map(&:id)).ids.to_set : Set.new
        found.to_h { [ it.code, read(it, blocked: blocked.include?(it.id)) ] }
      end

      def self.read(task, blocked: false)
        Task.new(code: task.code, title: task.title, due_on: task.due_on, effort_minutes: task.effort_minutes,
          status: blocked ? "bloqueada" : task.status, open: task.open?)
      end
      private_class_method :read
    end
  end
end
