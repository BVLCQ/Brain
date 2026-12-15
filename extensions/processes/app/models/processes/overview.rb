module Processes
  # The hours a month the owner's active processes take, by area (K-02; Brain 2's Visão geral and Áreas): each process
  # computes its own, and a process whose recurrence or duration is missing counts with none.
  class Overview
    Row = Data.define(:area, :processes, :hours_per_month)

    def by_area
      active.group_by(&:area_slug).sort.map do |area, processes|
        Row.new(area:, processes: processes.size, hours_per_month: processes.sum(0.0) { it.hours_per_month || 0.0 })
      end
    end

    def hours_per_month
      active.sum(0.0) { it.hours_per_month || 0.0 }
    end

    private
      def active
        @active ||= Process.active.order(:code).to_a
      end
  end
end
