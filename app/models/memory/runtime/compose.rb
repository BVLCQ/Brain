# One Compose project of the Hindsight service (config/brain/hindsight/compose.yaml): the arguments and the environment
# every `docker compose` call of it gets, so each call names its own project and files and nothing else is touched.
#
# - Every call carries `-p <project>`, its `--project-directory` and its files by absolute path: a container of another
#   project (Brain 2's `segundo-cerebro`, the installed Brain's, a developer's) is never named.
# - The environment is built here, never inherited: Compose fills the files' `${…}` from its own environment before the
#   `--env-file`, so a variable left in Brain's (a stray `HINDSIGHT_API_*` key, a floating image) would reach the
#   container. It gets the PATH and HOME it needs, a local Docker socket when one is set, the port and the image: the
#   container's own `HINDSIGHT_API_*` variables come only from the env file (Memory::EnvFile).
# - The image is a digest, never a floating tag, and the port is on loopback, never one of the owner's services.
class Memory::Runtime::Compose
  FILE = Rails.root.join("config/brain/hindsight/compose.yaml")
  FULL_FILE = Rails.root.join("config/brain/hindsight/compose.full.yaml")
  DEV_FILE = Rails.root.join("config/brain/hindsight/compose.dev.yaml")
  FRESH_FILE = Rails.root.join("config/brain/hindsight/compose.fresh.yaml")

  # The volumes: compose.yaml's own, or, after a memory was started over (#406), a pair named by the moment it was.
  FIRST_VOLUMES = %w[ brain3-hindsight-data brain3-hindsight-auth ].freeze
  VOLUMES = /\A\d{14}\z/

  # Hindsight's image, by digest. The pin itself is the default in compose.yaml, read from there so it has one home.
  IMAGE = %r{\Aghcr\.io/vectorize-io/hindsight@sha256:[0-9a-f]{64}\z}
  PINNED_IMAGE = FILE.read[/BRAIN_HINDSIGHT_IMAGE:-([^}\s]+)\}/, 1].then do |image|
    IMAGE.match?(image.to_s) ? image.freeze : raise("compose.yaml must pin Hindsight's image by digest")
  end

  # The owner's services and the development servers, which a Hindsight never takes: Brain 2's Hindsight (8888) and its
  # control plane (9999), LM Studio (1234), Brain 2's bridge (8787), the installed Brain (8790), the delivery platform's
  # (8105) and the development and evidence servers (3000–3002).
  RESERVED_PORTS = [ 1234, 3000, 3001, 3002, 8105, 8787, 8790, 8888, 9999 ].freeze

  # Docker's socket may be another machine's (`tcp://`, `ssh://`): only a local one is passed on.
  LOCAL_SOCKET = %r{\Aunix:///}

  attr_reader :project, :port, :image, :volumes

  def self.port_allowed?(port)
    port.is_a?(Integer) && port.between?(1024, 65_535) && RESERVED_PORTS.exclude?(port)
  end

  # The pairs among these names of Docker's, by their moment.
  def self.volumes_in(names, project:)
    names.filter_map { it[/\A#{Regexp.escape(project)}-data-(\d{14})\z/, 1] }
  end

  # A pair as Docker names it, the database's first: the project's first volumes, or those of a moment.
  def self.volume_names(project, volumes = nil)
    volumes ? %w[ data auth ].map { "#{project}-#{it}-#{volumes}" } : FIRST_VOLUMES.map { "#{project}_#{it}" }
  end

  def initialize(project:, directory:, files:, port:, image: PINNED_IMAGE, volumes: nil, env_file: nil, home:, path:)
    raise ArgumentError, "not a Compose project name: #{project.inspect}" unless Memory::Runtime::Lock::PROJECT.match?(project.to_s)
    raise ArgumentError, "Hindsight's image is pinned by digest, not #{image.inspect}" unless IMAGE.match?(image.to_s)
    raise ArgumentError, "port #{port.inspect} is not a free loopback port Brain may take" unless self.class.port_allowed?(port)
    raise ArgumentError, "not a pair of volumes: #{volumes.inspect}" unless volumes.nil? || VOLUMES.match?(volumes.to_s)

    @project, @directory, @port, @image, @volumes, @env_file, @home, @path =
      project.to_s, Pathname(directory), port, image, volumes, env_file, home.to_s, path
    @files = [ *files, (FRESH_FILE if volumes) ].compact.map { Pathname(it).expand_path }
  end

  def arguments(*command)
    [ "compose", "-p", project, "--project-directory", @directory.to_s, *([ "--env-file", @env_file.to_s ] if @env_file),
      *@files.flat_map { [ "-f", it.to_s ] }, *command ]
  end

  def volume_names = self.class.volume_names(project, volumes)

  def environment
    {
      "PATH" => @path, "HOME" => @home, "LANG" => "en_US.UTF-8",
      "BRAIN_HINDSIGHT_PORT" => port.to_s, "BRAIN_HINDSIGHT_IMAGE" => image,
      **(volumes ? %w[ BRAIN_HINDSIGHT_DATA_VOLUME BRAIN_HINDSIGHT_AUTH_VOLUME ].zip(volume_names).to_h : {})
    }.merge(ENV.slice("XDG_RUNTIME_DIR")).merge(ENV.slice("DOCKER_HOST").select { |_, value| LOCAL_SOCKET.match?(value) })
  end
end
