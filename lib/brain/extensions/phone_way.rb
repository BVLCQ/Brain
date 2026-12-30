module Brain
  module Extensions
    # What Brain keeps of the way an extension gives a phone (N-14, spec/11 §3): `port` is where Brain listens for phones now, nil when it does
    # not, and `computer_ports` where it listens for the computer. `address` is the one that is on, or that is being taken back
    # (`state`: :open, :resting or :leaving, nil with none), and `sent_to` the port of Brain's it was turned on with. A turning on that was cut short
    # is :leaving with no address: it was not known yet. While Brain stops and starts it is :resting: taken back, and asked for again,
    # that one and no other.
    PhoneWay = Data.define(:port, :computer_ports, :address, :sent_to, :state) do
      def initialize(port:, computer_ports: [], address: nil, sent_to: nil, state: nil) = super

      def open? = state == :open
      # Whether the owner's word for this address holds.
      def standing? = open? || state == :resting
    end
  end
end
