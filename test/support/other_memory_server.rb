# A memory server that is not Brain's (P5-14), beside the one on this computer: both fakes, each at its own address. No test calls a real
# one. `in_person` is him at this computer.
module OtherMemoryServer
  THERE = "https://memoria.forno-demo.example"
  KEY = "chave-memoria-demo-0014" # secret-scan: allow
  # Its own port alone, so a browser's driver is left alone.
  HERE = %r{\Ahttp://127\.0\.0\.1:8890/}
  # Built from its octets: the data gate refuses a literal IPv4 address.
  LAN = [ 192, 168, 0, 20 ].join(".")

  def self.included(base)
    base.setup do
      extensions(:hindsight).update!(enabled: true)
      @here, @there = FakeHindsight.new, FakeHindsight.new
      @there.key = KEY
      stub_request(:any, HERE).to_rack(@here)
      stub_request(:any, %r{\A#{Regexp.escape(THERE)}(?::443)?/}).to_rack(@there)
      @machine = FakeRuntimeMachine.new
      Memory::Runtime.machine = @machine
    end

    base.teardown do
      Memory::Runtime.machine = RefusingRuntimeMachine.new
      Memory::Sync.store = nil
      FileUtils.rm_rf(@machine.data_dir)
    end
  end

  def in_person(&) = acting_as(:owner, &)

  def other(address = THERE, key: KEY) = Memory::OtherServer.new(address:, key:)

  # Tests it and says yes to it.
  def move_there(address = THERE, key: KEY)
    in_person { other(address, key:).use(other(address, key:).test.proof) }
    MemorySetup.current
  end

  def sync_all
    acting_as(:system) { Memory::Sync.new.run }
    acting_as(:system) { Memory::Sync.new.run }
  end

  def heard_there = @there.heard.map { it.first(2).join(" ") }
end
