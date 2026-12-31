# A Docker that remembers, for the tests of what an uninstall takes away: containers and volumes that a command of a FakeRuntimeMachine really
# removes, with Docker's own refusals: a volume that a container uses stays, and so does one marked `stuck`. It lists as Docker does, only the
# running ones without `--all` and cut short without `--no-trunc`, by the filters it is given; an argument it does not know fails the test, in
# an error no rescue of the app takes. Nothing of this computer is asked.
class FakeDocker
  Container = Struct.new(:id, :name, :folder, :volumes, :project, :service, :running)
  FIRST = Memory::Runtime::Compose.volume_names("brain3-memory").freeze
  LISTED = "{{.ID}}\t{{.Names}}\t{{.Label \"com.docker.compose.project.working_dir\"}}\t{{.Mounts}}"
  # What Docker leaves of an id and of a mount's name when it cuts them.
  SHORT_ID, SHORT_NAME = 12, 15

  attr_reader :containers, :volumes, :stuck, :machine
  attr_accessor :off, :before

  def initialize(machine)
    @machine, @containers, @volumes, @stuck = machine.installed!, [], [], []
    machine.answer(%r{\A\S+/docker }, ->(argv) { answer(argv.drop(1)) })
  end

  # A server of the folder's Brain, with its volumes.
  def serve(folder, name: "brain3-hindsight", volumes: FIRST, project: "brain3-memory", service: "hindsight", running: true)
    @volumes |= volumes
    Container.new(SecureRandom.hex(32), name, folder.to_s, volumes, project, service, running).tap { containers << it }
  end

  def did(pattern) = machine.lines.grep(pattern)

  private
    # Docker's client says where it points with the server off too.
    def answer(argv)
      return "unix:///var/run/docker.sock" if argv == [ "context", "inspect", "--format", "{{.Endpoints.docker.Host}}" ]
      return false if off
      before&.call(argv)
      return false if off

      case argv
      in [ "ps", *asked ] then list(asked)
      in [ "volume", "ls", "--filter", /\Aname=/ => named, "--format", "{{.Name}}" ] then volumes.select { it.include?(named.delete_prefix("name=")) }.join("\n")
      in [ "stop", "-t", /\A\d+\z/, /\A\h{64}\z/ => id ] then containers.find { it.id == id }&.then { it.running = false; true }
      in [ "rm", "--force", /\A\h{64}\z/ => id ] then stuck.exclude?(id) && containers.reject! { it.id == id }.present?
      in [ "volume", "rm", name ] then stuck.exclude?(name) && containers.none? { it.volumes.include?(name) } && volumes.delete(name).present?
      in [ "network", "rm", "brain3-memory_default" ] then containers.none? { it.project == "brain3-memory" }
      else raise NotImplementedError, "docker #{argv.join(" ")}"
      end
    end

    def list(asked)
      flags, options = asked.partition { it.in?(%w[ --all --no-trunc ]) }
      found = options.each_slice(2).inject(containers) do |here, option|
        case option
        in [ "--filter", /\Alabel=com\.docker\.compose\.project=(.+)/ ] then here.select { it.project == $1 }
        in [ "--filter", /\Alabel=com\.docker\.compose\.service=(.+)/ ] then here.select { it.service == $1 }
        in [ "--format", LISTED ] then here
        else raise NotImplementedError, "docker ps #{option.join(" ")}"
        end
      end
      found = found.select(&:running) unless flags.include?("--all")
      whole = flags.include?("--no-trunc")
      found.map do |container|
        mounts = container.volumes.map { whole ? it : it.truncate(SHORT_NAME, omission: "…") }
        [ whole ? container.id : container.id.first(SHORT_ID), container.name, container.folder, mounts.join(",") ].join("\t")
      end.join("\n")
    end
end
