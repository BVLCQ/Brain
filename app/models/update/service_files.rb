# What Atualização says of the files that start Brain with the system (spec/08 §5). Before the press, from the digests the release
# publishes, with no package downloaded: `:changes`, or why the one here will stay when this version changes it, `:other`, `:closed` or
# `:unread` (Brain::Updater::ServiceFiles). After it, what the updater wrote in the job.
module Update::ServiceFiles
  class << self
    def notice(found)
      role, path = Brain::Updater::ServicePlan.places(instance).first
      return unless role

      changes = changes?(found, role)
      return (:unread if changes) unless mine

      live = Brain::Updater::ServiceFiles.read(path)
      if live.nil? || !mine.wrote?(role, live) then :other if changes
      elsif changes || live != mine.text(role) then Brain::Updater::ServiceFiles.closed?(path) ? :closed : :changes
      end
    end

    # What an ended job has to tell of the one that counts, a key of `configurations.update.service_files.outcomes`, or nil.
    def outcome(job)
      changed, left = of_the_one_that_counts(job)

      if job["status"] != "succeeded" then :not_back if changed && owed?(job)
      elsif left then LEFT.include?(left) ? left.to_sym : :other
      elsif changed then owed?(job) ? :owed : :changed
      end
    end

    # What he can do about one that stayed, a key of `configurations.update.service_files.advice`: nil once the file is as this version
    # writes it, since he may have installed again after that update.
    def advice(job)
      _, left = of_the_one_that_counts(job)
      return if job["status"] != "succeeded" || left.nil? || left == "unsaid" || as_written?(job.dig("service_files", "starts"))

      left == "closed" ? :open_and_install : :install
    end

    private
      LEFT = %w[ other closed unsaid unread ].freeze
      private_constant :LEFT

      def instance = Uninstall.launcher.call

      # The files as this version writes them here; nil when service.env does not say with what.
      def mine
        environment = Brain::Launcher::Service.new(instance, runner: Uninstall.runner.call, up: -> { false }).environment
        Brain::Launcher::ServiceFiles.of(instance, environment)
      end

      # By the one that counts here: the other may change alone, and that is not how this system starts Brain.
      def changes?(found, role)
        system = instance.macos? ? "macos" : "linux"
        theirs = found["service_files"].to_h[system]
        theirs.is_a?(Hash) && theirs[role].is_a?(String) && theirs[role] != Brain::Launcher::ServiceFiles.fingerprints.dig(system, role)
      end

      def as_written?(role)
        path = Brain::Updater::ServicePlan.places(instance)[role]
        path && Brain::Updater::ServiceFiles.read(path)&.then { it == mine&.text(role) }
      end

      def of_the_one_that_counts(job)
        files = job["service_files"].to_h
        files.values_at("changed", "left").map { it.to_h[files["starts"]] }
      end

      def owed?(job) = job.dig("service_files", "owed").present?
  end
end
