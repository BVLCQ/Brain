# frozen_string_literal: true

require "pathname"
require "securerandom"
require_relative "durable"

module Brain
  module Updater
    # The folders of one update and the only moves it makes with live data (spec/08 §5): renames, each one flushed with
    # its folders, never a copy and never a delete.
    #
    #   <data>/storage/                     live
    #   <data>/update/staging-<id>/storage/ the migrated copy, becomes live
    #   <data>/update/previous-<id>/storage/ what was live before, kept
    #   <data>/update/failed-<id>/storage/  what a version that failed wrote, kept
    #   <data>/update/discarded-<id>/       a staging folder that was never used, kept
    #   <data>/update/backup-<id>/          the whole copy taken before the migration, restored by nothing
    #
    # `back!` undoes whatever part of the forward moves happened, judged from the folders themselves, so it is right after a
    # crash at any point of them, and right when run twice.
    class Swap
      # A shape renames cannot settle, with what is wrong (`shape`), so the owner is told what he will find (update.refused):
      # `no_storage` (no storage folder, live or kept), `occupied` (a folder is already where a rename would put one) or
      # `mismatch` (the version `current` names and the live storage do not agree).
      class Unresolvable < StandardError
        attr_reader :shape

        def initialize(shape, detail)
          @shape = shape.to_s
          super(detail)
        end
      end

      attr_reader :id

      def initialize(data_dir:, app_dir:, id:, durable: Durable.new)
        @data_dir = Pathname(data_dir)
        @app_dir = Pathname(app_dir)
        @id = id
        @durable = durable
      end

      def storage = @data_dir.join("storage")
      def update_dir = @data_dir.join("update")
      def staging_root = update_dir.join("staging-#{id}")
      def staged = staging_root.join("storage")
      def previous_root = update_dir.join("previous-#{id}")
      def previous = previous_root.join("storage")
      def failed_root = update_dir.join("failed-#{id}")
      def discarded = update_dir.join("discarded-#{id}")
      def backup = update_dir.join("backup-#{id}")
      def current = @app_dir.join("current")

      # storage/ aside, the migrated copy in its place. Two renames; a crash between them leaves no storage/, which back! finds.
      def forward_storage!
        raise Unresolvable.new(:no_storage, "#{staged} is not there") unless staged.directory?
        raise Unresolvable.new(:occupied, "#{previous} is already there") if previous.exist?

        previous_root.mkpath(mode: 0o700)
        @durable.dir(update_dir)
        @durable.rename(storage, previous)
        @durable.rename(staged, storage)
      end

      # `current` is a relative link, as script/install makes it, renamed over the old one in one move.
      def point_current(target)
        draft = current.dirname.join(".current.#{SecureRandom.hex(4)}")
        File.symlink(target, draft)
        @durable.rename(draft, current)
      end

      def current_target = File.readlink(current)

      # Whether any live data moved or `current` changed: what a rollback has something to undo for.
      def touched?(previous_target)
        previous.exist? || (current_target != previous_target)
      end

      # Everything back by renames: `current` to where it was, the storage that was live before back in place, what is
      # live now (a failed version's) set aside in failed-<id>/, a staging folder never used set aside in discarded-<id>/.
      def back!(previous_target)
        if previous.directory?
          if storage.exist?
            raise Unresolvable.new(:occupied, "#{failed_root.join("storage")} is already there") if failed_root.join("storage").exist?

            failed_root.mkpath(mode: 0o700)
            @durable.dir(update_dir)
            @durable.rename(storage, failed_root.join("storage"))
          end
          @durable.rename(previous, storage)
        elsif !storage.directory?
          raise Unresolvable.new(:no_storage, "no storage folder, live or kept")
        end

        point_current(previous_target) if current_target != previous_target
        set_staging_aside!
      end

      def set_staging_aside!
        return unless staging_root.exist?
        raise Unresolvable.new(:occupied, "#{discarded} is already there") if discarded.exist?

        @durable.rename(staging_root, discarded)
      end

      # The migrated storage and the new code agree: what a settle that goes forward needs. The folders say it, not the
      # journal alone: the storage that was live before is kept aside in previous-<id>/, and nothing was set aside in
      # failed-<id>/ (which only the way back does). Any other shape is not forward.
      def forward_consistent?(name)
        storage.directory? && current_target == "versions/#{name}" && previous.directory? && !failed_root.join("storage").exist?
      end
    end
  end
end
