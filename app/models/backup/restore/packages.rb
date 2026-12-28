# The packages of the declarative extensions a copy brings back (issue #372, ADR-0025 item 30). The folder they live in,
# `<data>/extensions/`, is this computer's and does not switch: a restore only adds to it what is not there.
#
# - Those of the copy that are not there are written beside it, in `<data>/restore/packages-<id>/`, by the preparation.
# - Once the restore is told, and not before, as until then the switch may go back, each is judged as any package is
#   (Declarative::Package) and takes its place by one rename. One that is there by then, whatever it is, stays as it is; one that is
#   refused is named, and its files stay in the copy. So is one that Brain fails to judge or to put there, whatever the error: it
#   never keeps the restore from being told.
# - It comes off (Backup::Restore::Openings, `brought`): it was not running here, whatever a row says.
# - Brain reads packages at a start, so it starts once more, when nothing is at work.
module Backup::Restore::Packages
  Declarative = Brain::Extensions::Declarative
  WAITING = /\Apackages-\h{12}\z/

  class << self
    # The names of the packages' folder now, sound or not.
    def here
      root ? root.children(false).map(&:to_s).select { Declarative.name?(it) }.sort : []
    rescue SystemCallError
      []
    end

    # By the disk, which may hold the name in other letters, or a link: something is there.
    def there?(name)
      root.join(name).lstat.present?
    rescue Errno::ENOENT, Errno::ENOTDIR
      false
    end

    # Brain's own name, or another extension's, which no package may take.
    def taken?(name) = !registry.packages.key?(name) && Declarative::Reserved.new(registry).name?(name)

    # Whether this computer's folder of packages cannot be looked into (no permission, a link that goes round): that says nothing
    # of the copy. None there yet is no trouble.
    def unreadable?
      return false unless root

      root.children
      there?("_")
      false
    rescue Errno::ENOENT, Errno::ENOTDIR
      false
    rescue SystemCallError
      true
    end

    # Of a copy's packages, those a restore brings: none while nobody can tell what is there.
    def missing(names) = root && !unreadable? ? names.reject { there?(it) || taken?(it) } : []

    # Where they wait until the restore is told.
    def waiting(id) = Backup::Restore.directory.join("packages-#{id}")

    # Puts them in their folder, and answers for the event which came and which did not. One that a settling cut short had put there
    # already waits no more.
    def place(state)
      return {} if state.dig("plan", "files_from")

      ended = Array(state.dig("plan", "brought")).group_by { |name| put(waiting(state["id"]).join(name), name) }
      { packages: ended[:came], packages_left: ended[:refused], packages_failed: ended[:failed] }.compact_blank
    end

    def discard(id) = (FileUtils.rm_rf(waiting(id)) if id.to_s.match?(/\A\h{12}\z/))

    # What a restore that died left waiting. Asked before another begins, when the last one was told.
    def sweep
      Backup::Restore.directory.glob("packages-*").each { FileUtils.rm_rf(it) if it.basename.to_s.match?(WAITING) && it.directory? && !it.symlink? }
    end

    # The five-minute look (Backup::Schedule.tick): Brain starts again for those that came, once, when it would cut nothing.
    # Answers whether it does.
    def start_again(job = Backup::Restore.job)
      came = Array(job.read&.fetch("packages", nil))
      return false if came.empty? || Backup::Restore.unsettled?

      unread = came - registry.packages.keys - registry.broken.keys
      return false if unread.any? && (Update.job.running? || Extension::Natives.something_at_work?)

      job.update { it["packages"] = nil }
      Brain::NativeExtensions.restart if unread.any?
      unread.any?
    end

    private
      def root = Declarative.root
      def registry = Brain::Extensions.registry

      def put(from, name)
        return there?(name) ? :came : :refused unless from.directory?
        return :refused if there?(name)

        root.mkpath(mode: 0o700)
        Declarative.folders(root)
        # A guess of the lint keeps no package from coming: the start that follows judges it, with its row in place, and says so.
        Declarative::Package.read(from, reserved: Declarative::Reserved.new(registry), known: ->(_package) { true })
        Brain::Updater::Durable.new.then { it.tree(from); it.rename(from, root.join(name)) }
        :came
      rescue Brain::Extensions::Refused
        :refused
      rescue StandardError, SystemStackError => error
        Rails.logger.warn("restore: a package did not come: #{error.class}")
        :failed
      end
  end
end
