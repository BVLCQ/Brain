require "digest"
require "mcp"

module Brain
  # Who a bearer token is, for /mcp and for the command layer's JSON face (spec/03 §3, L-02): the access tokens the owner
  # issued on Configurações › Agentes or by `brain auth login`, and the ones the system gives each Auto-sync run
  # (AccessToken). One lookup answers everything the request needs, so the presence, the scopes and the signer always
  # come from the same token, read when the request arrives: a token revoked or expired a moment ago is refused on the
  # next request, an open MCP session's included (its transport is stateless and verifies every call).
  module BearerAuth
    # What a verified token gives the request: its scopes, the presence it speaks with (D-10) and the name its events
    # carry (F-04). `client_id` is the same name, as the mcp gem's AccessToken calls it.
    Credential = Data.define(:client_id, :scopes, :presence, :signer)

    # A token a test hands in (`with_tokens`), kept as its digest like a stored one.
    TokenSpec = Data.define(:digest, :client_id, :scopes, :presence)

    class Verifier < MCP::Server::OAuth::TokenVerifier
      def verify(token)
        Brain::BearerAuth.verify(token)
      end
    end

    @override_mutex = Mutex.new
    @override_tokens = nil

    class << self
      def verifier
        @verifier ||= Verifier.new
      end

      # The credential of a live token, or nil.
      def authenticate(raw_token)
        return nil if raw_token.blank?

        if (override = @override_mutex.synchronize { @override_tokens })
          from_spec(override, raw_token)
        elsif (access_token = AccessToken.authenticate(raw_token.to_s))
          access_token.note_use
          Credential.new(client_id: access_token.signer, scopes: access_token.scopes, presence: access_token.presence, signer: access_token.signer)
        end
      end

      # The mcp gem's verifier: its AccessToken, or InvalidTokenError (401). The presence rides in its claims, so /mcp lists
      # the tools for the voice the token speaks with (BrainMcp::Access) from the same lookup.
      def verify(raw_token)
        raise MCP::Server::OAuth::InvalidTokenError, "Token ausente" if raw_token.blank?

        credential = authenticate(raw_token) or raise MCP::Server::OAuth::InvalidTokenError, "Token inválido"
        MCP::Server::OAuth::AccessToken.new(token: raw_token.to_s, client_id: credential.client_id, scopes: credential.scopes,
          claims: { "presence" => credential.presence })
      end

      # The header is read as bytes: what a caller sends may be no text at all.
      def extract_bearer(authorization_header)
        scheme, token = authorization_header.to_s.b.split(" ", 2)
        return nil unless scheme&.casecmp?("Bearer") && token.present?

        token.strip
      end

      # Tests only: these tokens, and no stored one, verify inside the block.
      def with_tokens(token_map)
        specs = token_map.map do |raw, attrs|
          scopes = Array(attrs[:scopes] || attrs["scopes"] || %w[read]).map(&:to_s)
          client_id = (attrs[:client_id] || attrs["client_id"] || "test-agent").to_s
          presence = (attrs[:presence] || attrs["presence"] || "agent").to_s
          TokenSpec.new(digest: Digest::SHA256.hexdigest(raw.to_s), client_id: client_id, scopes: scopes, presence: presence)
        end
        previous = nil
        @override_mutex.synchronize do
          previous = @override_tokens
          @override_tokens = specs
        end
        yield
      ensure
        @override_mutex.synchronize { @override_tokens = previous }
      end

      private
        def from_spec(specs, raw_token)
          candidate = Digest::SHA256.hexdigest(raw_token.to_s)

          if (spec = specs.find { ActiveSupport::SecurityUtils.secure_compare(it.digest, candidate) })
            Credential.new(client_id: spec.client_id, scopes: spec.scopes, presence: spec.presence, signer: spec.client_id)
          end
        end
    end
  end
end
