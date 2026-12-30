module Tailscale
  # What this computer serves through Tailscale, as Tailscale lists it. The owner may serve other things of his: they are looked at to
  # keep away from them, and to see whether the internet reaches a port of Brain's (Funnel), and none is kept.
  class Served
    # What a proxy leads to: an address, or the port of this computer alone.
    TARGET = %r{\A(?:[a-z0-9+.-]+://)?(?:(?<host>\[[^\]]*\]|[^:/?\#\[\]]*):)?(?<port>\d{1,5})(?:[/?\#].*)?\z}i
    # One with no number, so on 80 or 443, which are never Brain's; or a socket file.
    NO_NUMBER = %r{\A(?:unix:|https?(?:\+insecure)?://(?:\[[^\]]*\]|[^:@/?\#\[\]]+)(?:[/?\#].*)?\z)}i
    # A name of another machine: its last part has a letter that no number has, and it does not say `localhost`.
    ELSEWHERE = /\A(?!.*localhost)(?:[a-z0-9_-]+\.)*(?!0x)[a-z0-9_-]*[a-z][a-z0-9_-]*\.?\z/i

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

    # Whether Funnel opens to the internet one of these ports of the computer. What it opens in one part may be served in another.
    def public?(ports)
      @all.flat_map { |part| group(part, "AllowFunnel").select { |_, open| open }.keys }.any? do |at|
        @all.flat_map { |part| targets(part, at) }.any? { reaches?(it, ports) }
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

      def targets(part, at)
        forwarded = group(group(part, "TCP")[at.rpartition(":").last], nil)["TCPForward"]
        [ forwarded, *group(group(group(part, "Web")[at], "Handlers"), nil).values.map { group(it, nil)["Proxy"] } ].compact
      end

      # Whether a target may lead to one of these ports of this computer: no other number and no other machine is said in a way Brain can
      # read. One that it cannot read is taken as Brain's, since the internet is on the other side.
      def reaches?(target, ports)
        found = TARGET.match(target.to_s)
        return !target.to_s.match?(NO_NUMBER) unless found

        ports.include?(found[:port].to_i) && !another_machine?(found[:host].to_s)
      end

      def another_machine?(host)
        return true if host.match?(ELSEWHERE)

        address = IPAddr.new(host.delete("[]")).native
        !address.loopback? && address.to_i.positive?
      rescue IPAddr::Error
        false
      end
  end
end
