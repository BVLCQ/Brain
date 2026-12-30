# Which of the two is on, as the disk and this computer say it now, whatever a job came to: what the page says first (P9-03a). Nothing of
# this computer is read before a switch.
class Brain2::Switch::Standing
  STATES = %w[ unread returned alone again halfway unseen ].freeze

  attr_reader :aside

  def initialize(aside = Brain2::Aside.current, computer: Brain2::Computer.new)
    @aside, @computer = aside, computer
  end

  def open? = aside.present? && aside.open?
  def switched? = open? && aside.switched?

  # nil while no switch began. `alone`: only this Brain works by itself. `again`: Brain 2 has something on after the switch. `halfway`: a
  # switch that did not end. `unseen`: nobody can tell now.
  def state
    return if aside.nil?

    @state ||= if aside.unread? then "unread"
    elsif !aside.open? then "returned"
    elsif on.nil? then "unseen"
    elsif !aside.switched? then "halfway"
    else on.any? ? "again" : "alone"
    end
  end

  # What was taken and is still away, and what of Brain 2's is on: `services`, `lines` and `screens`, each with how many.
  def away
    @away ||= counted("services" => aside.services_out(@computer).size, "lines" => aside.lines_out(@computer).size)
  rescue Brain2::Computer::Refused, Harness::Refused
    {}
  end

  def on
    return @on if defined?(@on)

    @on = begin
      found = Brain2::Import.asking { it.running(aside.folder, **@computer.reading) } if Brain2::Import.importer
      counted(found.slice("services", "lines", "screens").transform_values(&:size)) if found && !found["unsure"] && found["unread"].empty?
    rescue Brain2::Computer::Refused, Harness::Refused, Brain::Extensions::Refused, SystemCallError
      nil
    end
  end

  def auto_sync? = AutoSync::Settings.current.enabled?

  private
    def counted(numbers) = numbers.reject { |_, count| count.zero? }
end
