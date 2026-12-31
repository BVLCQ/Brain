# A Docker that remembers, for the tests of what an uninstall takes away: containers and volumes that a command of a FakeRuntimeMachine really
# removes, with Docker's own refusals: a volume that a container uses stays, and so does one marked `stuck`. Nothing of this computer is asked.
class FakeDocker
  Container = Struct.new(:id, :name, :folder, :volumes)
  FIRST = Memory::Runtime::Compose.volume_names("brain3-memory").freeze

  attr_reader :containers, :volumes, :stuck, :machine
  attr_accessor :off, :before

  def initialize(machine)
    @machine, @containers, @volumes, @stuck = machine.installed!, [], [], []
    machine.answer(%r{\A\S+/docker }, ->(argv) { answer(argv.drop(1)) })
  end

  # A server of the folder's Brain, with its volumes.
  def serve(folder, name: "brain3-hindsight", volumes: FIRST)
    @volumes |= volumes
    Container.new(SecureRandom.hex(32), name, folder.to_s, volumes).tap { containers << it }
  end

  def did(pattern) = machine.lines.grep(pattern)

  private
    # Docker's client says where it points with the server off too.
    def answer(argv)
      return "unix:///var/run/docker.sock" if argv.first == "context"
      return false if off
      before&.call(argv)
      return false if off

      case argv
      in [ "ps", * ] then containers.map { [ it.id, it.name, it.folder, it.volumes.join(",") ].join("\t") }.join("\n")
      in [ "volume", "ls", * ] then volumes.join("\n")
      in [ "stop", "-t", _, id ] then containers.any? { it.id == id }
      in [ "rm", "--force", id ] then stuck.exclude?(id) && containers.reject! { it.id == id }.present?
      in [ "volume", "rm", name ] then stuck.exclude?(name) && containers.none? { it.volumes.include?(name) } && volumes.delete(name).present?
      in [ "network", "rm", _ ] then true
      end
    end
end
