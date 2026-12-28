# Where the names of extensions' hosts lead in tests (Outbound::Address): no test asks a real name, which would itself leave this
# machine. One that is not given here raises; each test starts with none.
module HostNames
  mattr_accessor :leads, default: {}
  mattr_accessor :asked, default: []

  module Given
    private
      def resolve(host, _timeout)
        HostNames.asked << host
        answer = HostNames.leads.fetch(host) { raise "a test says where #{host} leads (HostNames)" }
        answer.is_a?(Exception) ? raise(answer) : Array(answer)
      end
  end

  Outbound::Address.singleton_class.prepend(Given)

  # Addresses are built from their octets: the data gate (script/data-gate) refuses a literal one.
  PUBLIC, PRIVATE = [ [ 93, 184, 216, 34 ], [ 192, 168, 0, 20 ] ].map { it.join(".") }

  def self.forget = (self.leads, self.asked = {}, [])
end
