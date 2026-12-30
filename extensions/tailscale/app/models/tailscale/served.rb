module Tailscale
  # What this computer serves through Tailscale, as Tailscale lists it. The owner may serve other things of his: they are looked at to
  # keep away from them, and to see whether the internet reaches a port of Brain's (Funnel), and none is kept.
  class Served
    LOOPBACK = %w[ localhost 127.0.0.1 ::1 [::1] 0.0.0.0 ].freeze
    TARGET = %r{\A(?:[a-z0-9+-]+://)?(?:(?<host>\[[^\]]*\]|[^:/]*):)?(?<port>\d{1,5})(?:/.*)?\z}i

    def self.read(program) = new(program.json("serve", "status", "--json"))

    # `said` is nil when nothing is served. A part that is not of the shape Brain knows is not "nothing": it is not known.
    def initialize(said)
      @kept = part(said)
      @all = [ @kept, *group(@kept, "Foreground").values.map { part(it) } ]
      @ports = @all.flat_map { group(it, "TCP").keys }
    end

    def taken?(port) = @ports.include?(port.to_s)

    # The addresses, as [ name, port ], that lead to Brain's `door` and that Brain may have turned on: the whole address, kept by Tailscale.
    def leading_to(door)
      group(@kept, "Web").filter_map do |address, site|
        name, _, port = address.rpartition(":")
        [ name, port.to_i ] if brains(group(site, "Handlers")["/"], door)
      end
    end

    def leads?(name, port, door) = leading_to(door).include?([ name, port ])

    # Whether he put something else beside Brain's at the same address.
    def shared?(name, port) = group(group(@kept, "Web")["#{name}:#{port}"], "Handlers").many?

    # Whether Funnel opens to the internet one of these ports of the computer, or the address itself.
    def public?(ports, address: nil)
      @all.any? do |part|
        group(part, "AllowFunnel").select { |_, open| open }.keys.any? do |at|
          forwarded = group(group(part, "TCP")[at.rpartition(":").last], nil)["TCPForward"]
          targets = group(group(group(part, "Web")[at], "Handlers"), nil).values.map { group(it, nil)["Proxy"] }
          at == address || [ forwarded, *targets ].compact.any? { ports.include?(port_of(it)) }
        end
      end
    end

    private
      def part(said)
        return {} if said.nil?
        raise Program::Failed.new(:unread) unless said.is_a?(Hash)

        said
      end

      # The part of this name, or the thing itself; a name that is not there is an empty one.
      def group(said, name) = part(name ? part(said)[name] : said)

      def brains(handler, door) = group(handler, nil)["Proxy"].to_s.match?(%r{\Ahttp://127\.0\.0\.1:#{door}/?\z})

      # The port of this computer that a target leads to; nil when it leads to another machine.
      def port_of(target)
        found = TARGET.match(target.to_s)
        found[:port].to_i if found && (found[:host].to_s.empty? || LOOPBACK.include?(found[:host].downcase))
      end
  end
end
