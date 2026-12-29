# Where Brain's own calls may go now, as the policy itself answers it (J-07): each purpose with the hosts let through, outside this
# machine and in it. Privacidade draws it, so the page and the policy cannot say two things (test/privacy/destinations_test.rb).
class Outbound::Reach
  # `hosts` is ANY for the one purpose whose address he types himself.
  Way = Data.define(:purpose, :hosts)
  ANY = "*"

  # A name for "any", which leads nowhere, and this machine.
  SOMEWHERE = URI("https://git.example/").freeze
  HERE = URI("http://localhost/").freeze

  def initialize(policy = Outbound::Policy.new)
    @policy = policy
  end

  def outside = @outside ||= ways { |purpose| @policy.addresses_of(purpose).reject { local?(it) } }

  def here = @here ||= ways { |purpose| [ HERE, *@policy.addresses_of(purpose).select { local?(it) } ] }

  private
    def ways
      purposes.filter_map do |purpose|
        hosts = yield(purpose).select { allowed?(purpose, it) }.map { it == SOMEWHERE ? ANY : it.hostname.downcase }.uniq
        Way.new(purpose:, hosts:) if hosts.any?
      end
    end

    def purposes
      @purposes ||= Outbound::PURPOSES + Extension.on.order(:name).pluck(:name).map { "extension.#{it}" }
    end

    def allowed?(purpose, uri) = @policy.refusal_for(purpose, Outbound::Destination.new(uri)).nil?
    def local?(uri) = Outbound::Destination.new(uri).local?
end
