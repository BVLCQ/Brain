module Tailscale
  # How the way stands now, asked of Tailscale each time: what stops it, the name that would become public, and when the computer's sign-in
  # ends. What Brain keeps of the way comes from the Core (`Brain::Extensions.phone_way`).
  class Standing
    # The sign-in is spoken of this long before it ends.
    WARNED = 14.days

    # `kept` is the address Brain has on, or will put back as it starts; nil when it has none, or only one it is taking back.
    attr_reader :computer, :served, :kept, :problem

    # `within` is how many seconds all of it may take together: as long as a page waits, or nil for each question to have its own.
    def initialize(way, port: way.port, within: Program.patience[:look])
      @way, @port, @within = way, port, within
      @kept = Address.of(way.address) if way.standing? && way.address
      @problem = look
    rescue Program::Failed => failed
      @problem = failed.why
    end

    def name = computer.name

    # The day the sign-in ends, when it is near.
    def ends_on
      computer&.expires_at&.then { it.in_time_zone(Brain::Extensions.now.time_zone).strftime("%d/%m/%Y") if it.between?(Time.current, WARNED.from_now) }
    end

    private
      def look
        program = Program.find(within: @within)
        @computer = Computer.read(program)
        return computer.state unless computer.state == :running

        @served = Served.read(program)
        if served.public?([ @port, *@way.computer_ports ], address: kept&.authority) then :funnel
        elsif name.nil? || !computer.https then :https
        elsif kept && kept.name != name then :renamed
        elsif kept && @way.open? && !served.leads?(*kept.to_a, @port) then :lost
        elsif kept.nil? && Address.free(served, name, @port).nil? then :taken
        end
      end
  end
end
