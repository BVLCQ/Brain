module Tailscale
  # One address of this computer in the owner's network: its name there and a port. The port is the number of Brain's own door, or one of the
  # nine after it: none is a port Funnel has, so nobody opens the address to the internet by one more word.
  Address = Data.define(:name, :port) do
    self::FUNNELS = [ 443, 8443, 10_000 ].freeze
    self::CANDIDATES = 10

    def self.of(url)
      said = URI.parse(url)
      new(said.host, said.port)
    end

    def self.ports(door) = (door...(door + self::CANDIDATES)).select { it <= 65_535 } - self::FUNNELS

    # The one that leads to `door` already, which a turning on cut short left, or the first whose port nothing uses.
    def self.free(served, name, door)
      at = ports(door).find { served.leads?(name, it, door) } || ports(door).find { !served.taken?(it) }
      new(name, at) if at
    end

    # As Tailscale lists it, and as a browser writes it.
    def authority = "#{name}:#{port}"
    def url = "https://#{authority}"
    def to_a = [ name, port ]
  end
end
