module Tailscale
  # How this computer stands in the owner's Tailscale: signed in or not, its name, whether it may have `https`, and until when its sign-in
  # is good. The answer is asked for without the other devices, and the four things here are all that is kept of it.
  Computer = Data.define(:state, :name, :https, :expires_at) do
    # Tailscale's own words for its states, and the problem each one is; one that is not here is not known.
    self::STATES = { "Running" => :running, "NeedsLogin" => :signed_out, "NeedsMachineAuth" => :unapproved, "Stopped" => :closed,
      "Starting" => :starting, "NoState" => :starting }.freeze
    self::NAME = /\A[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+\z/

    def self.read(program)
      said = program.json("status", "--json", "--peers=false")
      raise Program::Failed.new(:unread) unless said.is_a?(Hash)

      own = said["Self"].is_a?(Hash) ? said["Self"] : {}
      name = own["DNSName"].to_s.downcase.delete_suffix(".")
      new(state: self::STATES.fetch(said["BackendState"], :unread), name: (name if name.match?(self::NAME)),
        https: Array(said["CertDomains"]).any? { it.to_s.downcase == name }, expires_at: time(own["KeyExpiry"]))
    end

    # A sign-in that never ends has no day, or the year 1.
    def self.time(said)
      Time.iso8601(said.to_s).then { it if it.year > 1 }
    rescue ArgumentError
      nil
    end
  end
end
