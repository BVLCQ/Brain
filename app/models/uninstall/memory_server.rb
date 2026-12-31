# The memory server that Brain put on this computer, as an uninstall takes it away (P8-20, spec/08 §9): its container, which starts again
# by itself, and, with "Apagar também meus dados", the volumes with the texts it read. It is done while Brain is still here to say what
# stayed, and last, so a cut leaves a Brain where he presses again.
#
# Every Brain of a computer uses one Compose project, so its name proves nothing:
#
# - a container is this Brain's when the label Compose gave it names this data folder, and it goes by its id;
# - a volume is, when such a container mounts it or the runtime's state file names it. With another Brain known on this computer
#   (`shared`), or another's container there, the volumes may have that one's texts too, and stay;
# - what is there afterwards is what Docker lists, never what a command answered.
#
# The images, Docker and LM Studio stay: other programs may use them.
class Uninstall::MemoryServer
  FOLDER_LABEL = "com.docker.compose.project.working_dir"
  FORMAT = "{{.ID}}\t{{.Names}}\t{{.Label \"#{FOLDER_LABEL}\"}}\t{{.Mounts}}"
  # What the database has, in seconds, to close before Docker ends it.
  STOP_GRACE = 30

  Container = Data.define(:id, :name, :folder, :volumes)

  def initialize(shared:, runtime: Memory::Runtime.new)
    @shared, @runtime = shared, runtime
  end

  # What the page asks about: `:none`, `:ours`, `:silent` (Brain put one here, and Docker does not answer now), `:other` (the server is
  # another Brain's, and may have this one's texts), or `:unsure` (volumes nobody can tell the owner of).
  def standing = @standing ||= look

  # A job of the memory at work would put back what is taken away.
  def busy? = Memory::Runtime::Kinds.running? || @runtime.lock.held?

  # The volumes, as Docker names them, for him to find.
  def volumes
    standing
    @volumes ||= recorded
  end

  # Whether a container of this Brain may be there to stop: none is when only its volumes were found.
  def container? = standing == :silent || @mine.present?

  # What stays, said where he was not asked about it: another Brain's server, or volumes nobody can tell the owner of.
  def unasked = unsure(volumes, @others.to_a)

  # The containers another data folder's Brain made, each with that folder: his own folder's old name may be one.
  def other_words(containers = @others.to_a) = containers.map { |container| said(container) }.to_sentence

  def volume_words = volumes.to_sentence.presence || I18n.t("uninstalls.volumes_unnamed")

  # Whether the volumes stay even with his data gone, as far as the page can tell.
  def keeps_volumes? = @shared || standing.in?(%i[ other unsure ]) || @others.present?

  # Takes it away and answers what stayed. The block runs before the first volume goes: what Brain says that the server has is over.
  def call(data:, &)
    @runtime.lock.hold { remove(data:, &) }
  rescue Memory::Runtime::Lock::Busy
    untouched(:server_busy, data:)
  rescue Run::Failure
    untouched(:server, data:)
  rescue StandardError => error
    Rails.error.report(error, handled: true)
    untouched(:server, data:)
  end

  # The local decider is a program of its own, that outlives the Brain that started it (ADR-0028). Answers what stayed.
  def stop_decider
    @runtime.decider.stop if @runtime.decider.server_lock.exist? && @runtime.decider.running?
    []
  rescue Run::Skipped
    []
  rescue Run::Failure
    [ Uninstall::Left.new(:decider) ]
  rescue StandardError => error
    Rails.error.report(error, handled: true)
    [ Uninstall::Left.new(:decider) ]
  end

  private
    def look
      @runtime.local_docker!
      containers, volumes = containers_here, volumes_here
      @mine, @others = containers.partition { ours?(it) }
      @volumes = proven(@mine) & volumes

      if @mine.any? || (@others.empty? && @volumes.any?) then :ours
      else
        @volumes = volumes
        if @others.any? then known? ? :other : :none
        else volumes.any? ? :unsure : :none
        end
      end
    rescue Run::Failure
      known? ? :silent : :none
    rescue StandardError => error
      Rails.error.report(error, handled: true)
      known? ? :silent : :none
    end

    def remove(data:)
      @runtime.local_docker!
      mine = containers_here.select { ours?(it) }
      volumes = proven(mine)
      mine.each do |container|
        @runtime.ask_docker("stop", "-t", STOP_GRACE.to_s, container.id, timeout: STOP_GRACE + 30)
        @runtime.ask_docker("rm", "--force", container.id, timeout: 60)
      end

      still = containers_here
      @runtime.ask_docker("network", "rm", "#{project}_default", timeout: 30) if still.empty?
      left = still.select { ours?(it) }.map { Uninstall::Left.new(:container, name: it.name) }
      return left unless data

      others = still.reject { ours?(it) }
      if @shared || others.any?
        left << unsure(volumes_here, others) if volumes_here.any?
        return left
      end

      yield if block_given?
      (volumes & volumes_here).each { @runtime.ask_docker("volume", "rm", it, timeout: 60) }
      here = volumes_here
      left << Uninstall::Left.new(:volumes, names: (here & volumes).to_sentence) if here.intersect?(volumes)
      left << unsure(here - volumes, []) if (here - volumes).any?
      left
    end

    # Docker does not let a volume go while a container has it, so the container is named first.
    def unsure(names, others)
      names = names.to_sentence.presence || I18n.t("uninstalls.volumes_unnamed")
      others.any? ? Uninstall::Left.new(:volumes_in_use, names:, containers: other_words(others)) : Uninstall::Left.new(:volumes_unsure, names:)
    end

    def said(container)
      folder = container.folder.gsub(/[[:cntrl:]]/, "").sub(/\A#{Regexp.escape(@runtime.machine.home.to_s)}(?=\/)/, "~")
      folder.empty? ? container.name : I18n.t("uninstalls.container_of", name: container.name, folder:)
    end

    # Docker was not reached, or stopped answering in the middle: all of it may be there.
    def untouched(key, data:)
      [ Uninstall::Left.new(key, name: "brain3-hindsight"), (Uninstall::Left.new(:volumes, names: volume_words) if data) ].compact
    end

    def containers_here
      @runtime.docker_lines("ps", "--all", "--no-trunc", "--filter", "label=com.docker.compose.project=#{project}",
        "--filter", "label=com.docker.compose.service=#{Memory::Runtime::SERVICE}", "--format", FORMAT, timeout: 15).filter_map do |line|
        id, name, folder, mounts = line.split("\t")
        Container.new(id:, name:, folder: folder.to_s, volumes: volume_names(mounts.to_s.split(","))) if id.match?(/\A\h{12,64}\z/)
      end
    end

    def volumes_here = volume_names(@runtime.docker_lines("volume", "ls", "--filter", "name=#{project}", "--format", "{{.Name}}", timeout: 15))

    # Only names the memory runtime gives.
    def volume_names(names)
      names.select { it.in?(Memory::Runtime::Compose.volume_names(project)) || it.match?(/\A#{Regexp.escape(project)}-(data|auth)-\d{14}\z/) }
    end

    def ours?(container)
      folder, own = container.folder, @runtime.machine.data_dir.to_s
      folder.present? && (File.expand_path(folder) == File.expand_path(own) || File.identical?(folder, own))
    end

    def proven(mine) = mine.flat_map(&:volumes) | recorded

    # What the runtime's state file names: the volumes in use, those of a memory started over, and those it left.
    def recorded
      state = @runtime.state
      moments = [ *([ state.volumes ] if server_recorded?), *[ state.former, state.tried ].select(&:any?).map { it["volumes"] } ]
      volume_names(state.left) | moments.flat_map { Memory::Runtime::Compose.volume_names(project, it) }
    end

    def server_recorded? = @runtime.state.then { it.image.present? || it.made_with.any? }

    # Whether this Brain had a server here, as far as it remembers: a restored one has its documents and no state file.
    def known? = server_recorded? || @runtime.state.left.any? || Memory::Document.exists?

    def project = @runtime.profile.project
end
