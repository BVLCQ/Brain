# frozen_string_literal: true

require "digest"
require "pathname"
require_relative "durable"

module Brain
  module Updater
    # The files that start Brain, moved with the version (spec/08 §5): what ServicePlan found to replace goes in right after `current` does,
    # and comes back right before it does, so the version that runs and its file agree.
    #
    #   <data>/update/service-<id>/<role>.old, .new   both texts, kept as the storage's folders are
    #   <file>.<id>.partial                           the new text beside its place, before Brain is even stopped: a full disk is met
    #                                                 while nothing has changed, and what is left is a rename
    #   <file>.<id>.trial.partial                     gone at once: where that rename was tried (`rehearse`)
    #
    # These names and the job's record (`service_files`) are a promise too (spec/08 §5): after a kill, the version that comes settles what the
    # version that left wrote. The record has each file's place and the digests of both texts, and in `left` why one stays:
    #
    #   other    it is not as this version writes it: a change by hand, a link, or a text of Brain's this version does not know
    #   closed   it, or its folder, is closed to changes
    #   unsaid   the version that comes gave no text this Brain could still find itself by
    #   unread   this Brain could not read what it was installed with (service.env), so it could not tell
    #
    # What is in the place decides, never how far
    # the journal got: a file that is neither text was changed meanwhile by somebody, and stays. So each move is right after a cut at any
    # point, and right when run twice. Reconciliation runs the same ones.
    #
    # Such a file never keeps Brain closed. Where the disk refuses one with nobody left to give up the update, the job says which text is
    # `owed`, and each start of Brain tries again.
    class ServiceFiles
      # Nothing Brain wrote comes near it.
      LIMIT = 256 * 1024

      # What a full or failing disk answers: nobody closed anything, and no other file would fare better.
      FULL = [ Errno::ENOSPC, Errno::EDQUOT, Errno::EIO ].freeze

      class << self
        # The bytes of a file as Brain leaves one, or nil.
        def read(path)
          stat = File.lstat(path)
          File.binread(path) if stat.file? && stat.size <= LIMIT
        rescue SystemCallError
          nil
        end

        # Whether somebody closed the file, or its folder, to changes, as far as looking tells: `rehearse` is the last word. The mode is asked
        # apart, since a program run as root may write anything.
        def closed?(path)
          !File.lstat(path).mode.anybits?(0o200) || !File.writable?(path) || !File.writable?(File.dirname(path))
        rescue SystemCallError
          true
        end
      end

      def initialize(job:, update_dir:, id:, durable: Durable.new, log: ->(_line) { })
        @job, @folder, @id, @durable, @log = job, Pathname(update_dir).join("service-#{id}"), id, durable, log
      end

      # Leaves out, and notes, a file that could not be replaced. Raises when the disk is full, with nothing left beside the files.
      def prepare(plan)
        changed, left = plan.fetch("changed", {}), plan.fetch("left", {})
        return if changed.empty? && left.empty?

        keep(changed) if changed.any?
        @job.update do |job|
          job["service_files"] = { "starts" => plan["starts"], "left" => left, "changed" => changed.transform_values do |file|
            { "path" => file["path"], "old" => digest_of(file["old"]), "new" => digest_of(file["new"]) }
          end }
        end
        changed.each { |role, file| rehearse(file["path"], file["new"]) || stay(role) }
      rescue SystemCallError
        sweep
        raise
      end

      # The new version's in place, or the old version's back; raises when the disk refuses.
      def bring = turn("new", from: "old")
      def give_back = turn("old", from: "new")

      # The same with nobody to hear a refusal: true when nothing is owed. With nil, neither text is this Brain's any more.
      def settle(wanted)
        case wanted
        when "new" then bring
        when "old" then give_back
        else sweep
        end
        owe(nil)
        true
      rescue SystemCallError => error
        @log.call("the login service's file could not be put right now: #{error.class}: #{error.message}")
        owe(wanted)
        false
      end

      def owed = record["owed"]

      private
        def record = @job.read&.fetch("service_files", nil) || {}
        def changed = record["changed"] || {}

        def keep(changed)
          @folder.mkpath(mode: 0o700)
          @durable.dir(@folder.dirname)
          changed.each { |role, file| %w[ old new ].each { write(@folder.join("#{role}.#{it}"), file[it]) } }
          @durable.dir(@folder)
        end

        # Writes the new text beside the file, and does there what will be done to it: a rename over a second name of the very same file, which
        # meets whatever would refuse the real one (a lock of the Finder's, an access list, a folder of somebody else's, a disk that
        # is only read). true when it went through, with the text waiting.
        def rehearse(path, text)
          write(draft(path), text)
          trial(path).delete if trial(path).exist?
          File.link(path, trial(path))
          @durable.rename(draft(path), trial(path))
          @durable.rename(trial(path), draft(path))
          true
        rescue *FULL
          raise
        rescue SystemCallError => error
          @log.call("#{path} cannot be replaced, and stays: #{error.class}: #{error.message}")
          false
        end

        def stay(role)
          sweep(changed.slice(role))
          @job.update do |job|
            job["service_files"]["changed"].delete(role)
            job["service_files"]["left"][role] = "closed"
          end
        end

        def turn(wanted, from:)
          changed.each do |role, file|
            case digest(file["path"])
            when file[wanted] then next
            when file[from] then place(role, file, wanted)
            else leave(role)
            end
          end
          sweep
        end

        def place(role, file, wanted)
          waiting = draft(file["path"])
          write(waiting, @folder.join("#{role}.#{wanted}").binread) unless digest(waiting) == file[wanted]
          @durable.rename(waiting, file["path"])
        end

        def leave(role)
          @log.call("the login service's file (#{role}) was changed meanwhile, and stays")
          @job.update { it["service_files"]["left"][role] = "other" } unless record.dig("left", role)
        end

        def owe(wanted)
          @job.update { it["service_files"]["owed"] = wanted } if changed.any? && owed != wanted
        end

        def sweep(files = changed)
          files.values.flat_map { |file| [ draft(file["path"]), trial(file["path"]) ] }.each do |waiting|
            waiting.delete if waiting.exist?
          rescue SystemCallError => error
            @log.call("could not tidy up beside the login service's file: #{error.message}")
          end
        end

        # Both end in no name launchd or systemd reads, nor the installer or Desinstalar.
        def draft(path) = Pathname("#{path}.#{@id}.partial")
        def trial(path) = Pathname("#{path}.#{@id}.trial.partial")

        def write(path, text)
          path.delete if path.exist?
          File.open(path, File::WRONLY | File::CREAT | File::EXCL | File::BINARY, 0o600) do |file|
            file.write(text)
            file.flush
            @durable.sync(file)
          end
        end

        # nil for one closed meanwhile by its mode, which a rename would go past.
        def digest(path)
          text = self.class.read(path)
          digest_of(text) if text && File.lstat(path).mode.anybits?(0o200)
        rescue SystemCallError
          nil
        end
        def digest_of(text) = Digest::SHA256.hexdigest(text)
    end
  end
end
