# Where the exports go on this computer (spec/06 §4): `exports` in the data folder, or the folder the owner chose. How it is
# judged is LocalFolder's, and an export asks two things more. It is no folder of the system's nor of his settings, and no
# repository's, where a file of Brain's would be a change to commit. And its disk takes a second name for a file (a hard
# link), the one way to put a file in its place that the system refuses when the name is taken.
class Export::Folder < LocalFolder
  NAME, PROBE = "exports", ".brain-export"
  # What a cloud service keeps in macOS's Library is his own folder, and not a setting (ADR-0029 item 8).
  IN_THE_CLOUD = %r{/Library/(?:Mobile Documents|CloudStorage)/[^/]}
  # Where Brain keeps the versions before and its drafts, inside any folder of his, however a disk spells the name.
  KEPT = %w[ .previous .entrada ].freeze
  NO_LINKS = [ Errno::ENOTSUP, Errno::EOPNOTSUPP, Errno::ENOSYS, Errno::EPERM, Errno::EMLINK ].freeze

  class << self
    # `stored` is what the settings and an export's event keep: nil for the default one.
    def at(stored) = stored ? new(stored) : default

    def refused(reason) = Export::Refused.new(reason)
  end

  def prepare
    unless default?
      refuse :folder_systems if Repository.forbidden_reason(path).in?(%i[ root home private ]) && !to_s.match?(IN_THE_CLOUD)
      refuse :folder_brains if to_s.scrub.downcase.split("/").intersect?(KEPT)
      refuse :folder_repository if path.ascend.any? { it.join(".git").exist? }
    end
    super
    clear_old_probes
    self
  end

  private
    # What a kill in the middle of the proof left. One of an instant ago may be another Brain's, in a folder both use.
    def clear_old_probes
      path.children.each { it.delete if it.basename.to_s.match?(/\A#{Regexp.escape(PROBE)}-teste-\h{8}(-2)?\z/) && it.lstat.file? && it.lstat.mtime < 1.minute.ago }
    rescue SystemCallError
      nil
    end

    def try_writing
      super do |probe|
        second = Pathname("#{probe}-2")
        File.link(probe, second)
      rescue *NO_LINKS
        refuse :no_links
      ensure
        second.delete if second.exist?
      end
    end
end
