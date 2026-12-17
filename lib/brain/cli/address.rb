# frozen_string_literal: true

require "ipaddr"
require "uri"
require_relative "failure"

module Brain
  module Cli
    # Where the CLI may send its token (spec/01 §7, the Outbound rule for remote addresses): plain `http` only to this
    # computer (any 127.x.y.z address, ::1, localhost), `https` anywhere else, and never an address that carries a user or a
    # password, a query or a fragment.
    #
    # Plain Ruby, no Rails: bin/brain loads it with the standard library alone.
    module Address
      LOCALHOST = "localhost"

      module_function

      # The base address, without a trailing slash, or a usage refusal that says why.
      def check(url)
        uri = parse(url)
        host = uri.host.to_s.delete_prefix("[").delete_suffix("]")

        if !%w[ http https ].include?(uri.scheme) || host.empty?
          refuse(nil, "precisa começar por http:// ou https:// e ter um endereço")
        elsif uri.userinfo
          refuse(nil, "não pode levar usuário nem senha")
        elsif uri.query || uri.fragment
          refuse(origin(uri), "não pode levar consulta nem fragmento")
        elsif uri.scheme == "http" && !loopback?(host)
          refuse(origin(uri), "usa http fora deste computador; o token só viaja sem criptografia até 127.0.0.1 ou localhost, e para outro endereço precisa de https")
        else
          url.to_s.sub(%r{/+\z}, "")
        end
      end

      def loopback?(host)
        host.casecmp?(LOCALHOST) || IPAddr.new(host).loopback?
      rescue IPAddr::Error
        false
      end

      def parse(url)
        URI.parse(url.to_s)
      rescue URI::InvalidURIError
        refuse(nil, "não é um endereço válido")
      end

      # What a refusal names: the scheme, the host and the port, never a path, a query or a password that may hold a secret.
      def origin(uri)
        "#{uri.scheme}://#{uri.host}:#{uri.port}"
      end

      def refuse(url, reason)
        raise Failure.new("usage", "O endereço do Brain#{" (#{url})" if url} #{reason}.")
      end
    end
  end
end
