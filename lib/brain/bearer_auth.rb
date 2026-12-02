require "digest"
require "mcp"

module Brain
  # Phase 0 bearer token verification shared by /mcp and JSON controller actions.
  # Replaced by database-backed ApiToken records in Phase 1.
  module BearerAuth
    TokenSpec = Data.define(:digest, :client_id, :scopes)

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

      def verify(raw_token)
        raise MCP::Server::OAuth::InvalidTokenError, "Token ausente" if raw_token.blank?

        candidate_digest = Digest::SHA256.hexdigest(raw_token.to_s)
        matched = active_tokens.find do |spec|
          ActiveSupport::SecurityUtils.secure_compare(spec.digest, candidate_digest)
        end
        raise MCP::Server::OAuth::InvalidTokenError, "Token inválido" unless matched

        MCP::Server::OAuth::AccessToken.new(
          token: raw_token.to_s,
          client_id: matched.client_id,
          scopes: matched.scopes
        )
      end

      def extract_bearer(authorization_header)
        return nil if authorization_header.blank?

        scheme, token = authorization_header.to_s.split(" ", 2)
        return nil unless scheme&.casecmp?("Bearer") && token.present?

        token.strip
      end

      def with_tokens(token_map)
        specs = token_map.map do |raw, attrs|
          scopes = Array(attrs[:scopes] || attrs["scopes"] || %w[read]).map(&:to_s)
          client_id = (attrs[:client_id] || attrs["client_id"] || "test-agent").to_s
          TokenSpec.new(digest: Digest::SHA256.hexdigest(raw.to_s), client_id: client_id, scopes: scopes)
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

      def active_tokens
        override = @override_mutex.synchronize { @override_tokens }
        return override unless override.nil?

        specs = []
        if ENV["BRAIN_MCP_TOKEN"].present?
          specs << TokenSpec.new(
            digest: Digest::SHA256.hexdigest(ENV["BRAIN_MCP_TOKEN"]),
            client_id: "brain-env-write",
            scopes: %w[read write]
          )
        end
        if ENV["BRAIN_MCP_READ_ONLY_TOKEN"].present?
          specs << TokenSpec.new(
            digest: Digest::SHA256.hexdigest(ENV["BRAIN_MCP_READ_ONLY_TOKEN"]),
            client_id: "brain-env-read",
            scopes: %w[read]
          )
        end
        specs
      end
    end
  end
end
