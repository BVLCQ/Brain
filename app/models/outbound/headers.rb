# What a caller may write in a call's headers (P7-03b). The policy judges the host in the address, and a request says one in its
# headers too: with another one there, a server that holds many sites answers for a site nobody judged, and gets the key with it.
# So no caller names a host, a proxy or how the connection works: Net::HTTP writes those, from the address that was judged.
module Outbound::Headers
  # The characters of a header's name (RFC 9110, a token): no space, no colon, so `:authority` and `Host ` are none.
  NAME = /\A[!#$%&'*+.^_`|~0-9a-z-]+\z/i

  CLOSED = Regexp.union(
    /\A(?:host|forwarded|via|alt-used|x-(?:.+-)?host(?:-override)?|x-(?:forwarded|original|rewrite|real)-.+)\z/,
    /\Aproxy-.+\z/,
    /\A(?:connection|keep-alive|upgrade|te|trailer|transfer-encoding|content-length|expect|http2-settings)\z/
  )

  # The headers as they go, the very ones judged here: text, one of each name. An error names the header and never says its value,
  # which may be a key.
  def self.plain(headers)
    seen = Set.new
    headers.to_a.to_h do |name, value|
      name = name.to_s
      # Many servers read `_` as `-`.
      known = name.downcase.tr("_", "-")
      raise ArgumentError, "an Outbound header has a name with no space or colon, and a text" unless NAME.match?(name) && value.is_a?(String)
      raise ArgumentError, "an Outbound header is one line" if value.match?(/[\r\n\0]/)
      raise ArgumentError, "an Outbound call does not write the header #{known}: it is the connection's" if CLOSED.match?(known)
      raise ArgumentError, "an Outbound call has the header #{known} twice" unless seen.add?(known)

      [ name, value.dup ]
    end
  end
end
