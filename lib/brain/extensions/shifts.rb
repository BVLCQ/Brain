module Brain
  module Extensions
    # The owner's shifts (B-14) as an extension reads them (`reads: [shifts.read]`, P6-02b). Rotina is their one editor.
    module Shifts
      # A weekday (1 is Monday), and a start and an end on the clock of the machine's zone, "HH:MM". One that ends before
      # it starts runs past midnight.
      Shift = Data.define(:weekday, :start_time, :end_time) do
        def overnight? = end_time < start_time
      end

      def self.all
        ::Shift.ordered.map { Shift.new(weekday: it.weekday, start_time: it.start_time, end_time: it.end_time) }
      end
    end
  end
end
