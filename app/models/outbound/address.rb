require "ipaddr"

# Where a name leads, for a host an extension declared (R4, ADR-0030 item 32). The name is public, and whoever holds it may
# point it at his own network, so the call goes only when every address it has is on the internet, and to the very one judged
# here: asked twice, a name may answer twice.
module Outbound::Address
  NETWORKS = ->(blocks) { blocks.map { |octets, prefix| IPAddr.new("#{octets.join(".")}/#{prefix}") } }
  # What of IPv4 is not the internet's: this machine, private and link-local networks, a carrier's, tests', multicast and what is reserved.
  NOT_PUBLIC = NETWORKS.([ [ [ 0, 0, 0, 0 ], 8 ], [ [ 10, 0, 0, 0 ], 8 ], [ [ 100, 64, 0, 0 ], 10 ], [ [ 127, 0, 0, 0 ], 8 ], [ [ 169, 254, 0, 0 ], 16 ], [ [ 172, 16, 0, 0 ], 12 ],
    [ [ 192, 0, 0, 0 ], 24 ], [ [ 192, 0, 2, 0 ], 24 ], [ [ 192, 88, 99, 0 ], 24 ], [ [ 192, 168, 0, 0 ], 16 ], [ [ 198, 18, 0, 0 ], 15 ], [ [ 198, 51, 100, 0 ], 24 ],
    [ [ 203, 0, 113, 0 ], 24 ], [ [ 224, 0, 0, 0 ], 3 ] ]).freeze
  # Of IPv6, only this block is the internet's, less what in it stands for another network's address or for none.
  PUBLIC_6 = IPAddr.new("2000::/3")
  NOT_PUBLIC_6 = %w[ 2001::/23 2001:db8::/32 2002::/16 3fff::/20 ].map { IPAddr.new(it) }.freeze
  # An IPv4 address behind an IPv6 one, as a network with no IPv4 of its own writes it.
  TRANSLATED = IPAddr.new("64:ff9b::/96")

  class << self
    # The address to connect to, IPv4 first, or nil when any of the name's is not public, or it has none. Raises as a connection would when the
    # name leads nowhere.
    def public_of(host, timeout:)
      addresses = resolve(host, timeout)
      addresses.min_by { it.include?(":") ? 1 : 0 } if addresses.all? { public?(it) }
    end

    def public?(text)
      address = IPAddr.new(text)
      address = address.native if address.ipv4_mapped?
      address = IPAddr.new(address.to_i & 0xffff_ffff, Socket::AF_INET) if address.ipv6? && TRANSLATED.include?(address)

      address.ipv4? ? NOT_PUBLIC.none? { it.include?(address) } : PUBLIC_6.include?(address) && NOT_PUBLIC_6.none? { it.include?(address) }
    rescue IPAddr::Error
      false
    end

    private
      def resolve(host, timeout) = Timeout.timeout(timeout, Net::OpenTimeout) { Addrinfo.getaddrinfo(host, nil, nil, :STREAM).map(&:ip_address).uniq }
  end
end
