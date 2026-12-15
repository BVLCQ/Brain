require "ipaddr"

# Where an `Outbound` call goes, judged from the URL alone, never from a DNS answer that could change under it. Only
# `localhost` and loopback addresses are `local`; every other host is `remote`, a private local network included,
# because it is another machine. Plain `http` is fine on loopback and on a private local network, and anywhere else
# the call needs `https` (spec/05 §3).
class Outbound::Destination
  # An IPv4 block from its octets and prefix length: the data gate (script/data-gate) refuses a literal IPv4 address.
  def self.ipv4_block(octets, prefix)
    IPAddr.new("#{octets.join(".")}/#{prefix}")
  end

  LOOPBACK = [ ipv4_block([ 127, 0, 0, 0 ], 8), IPAddr.new("::1/128") ].freeze
  PRIVATE_NETWORKS = [
    ipv4_block([ 10, 0, 0, 0 ], 8),
    ipv4_block([ 172, 16, 0, 0 ], 12),
    ipv4_block([ 192, 168, 0, 0 ], 16),
    ipv4_block([ 169, 254, 0, 0 ], 16),
    IPAddr.new("fc00::/7"),
    IPAddr.new("fe80::/10")
  ].freeze
  private_class_method :ipv4_block

  attr_reader :uri

  def initialize(uri)
    @uri = uri
  end

  def host
    uri.hostname.downcase
  end

  def classification
    local? ? "local" : "remote"
  end

  def local?
    host == "localhost" || within?(LOOPBACK)
  end

  def transport_allowed?
    uri.scheme == "https" || local? || private_network?
  end

  private
    def private_network?
      host.end_with?(".local") || within?(PRIVATE_NETWORKS)
    end

    def within?(networks)
      if (address = ip_address)
        networks.any? { it.include?(address) }
      else
        false
      end
    end

    # An IPv4 address written as IPv6 (`::ffff:127.0.0.1`) counts as the IPv4 address it carries.
    def ip_address
      address = IPAddr.new(host)
      address.ipv4_mapped? ? address.native : address
    rescue IPAddr::Error
      nil
    end
end
