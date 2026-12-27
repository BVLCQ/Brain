# frozen_string_literal: true

require "fileutils"
require "json"
require_relative "../swap"
require_relative "job"

module Brain
  module Updater
    module Restore
      # The folders of one restore, and the only moves it makes with live data (spec/06 §6): renames of whole folders, each
      # flushed, as the updater's (Updater::Swap). Two places change hands, the databases' (`storage/`) and the originals'
      # (`files/`):
      #
      #   <data>/storage/, <data>/files/   live
      #   <data>/restore/staging-<id>/     the new data folder, made and proved beside the live one
      #   <data>/restore/kept-<id>/        what was live before, whole, until the owner lets it go, with a note (`brain.json`) of
      #                                    until when it was: a folder's own date moves whenever something in it does.
      #                                    He lets it go (Backup::Restore::LettingGo): releasing-<id>-<act>, then released-<id>
      #   <data>/restore/discarded-<id>/   a new data folder that never went live
      #   <data>/restore/failed-<id>/      one that did and did not hold, with whatever was written on it
      #
      # The way back from a restore (`files_from`) is the same switch: its databases are a copy made of the kept ones, so a
      # migration never touches those, and its files are the kept folder's own.
      #
      # `back!` judges each place by what is on the disk, so it is right after a cut at any point and right when run twice.
      class Swap < Updater::Swap
        PLACES = %w[ storage files ].freeze
        KEPT = /\Akept-[A-Za-z0-9_-]+\z/
        NOTE = "brain.json"

        def self.for(state, **) = new(id: state.fetch("id"), files_from: state.dig("plan", "files_from"), **)

        def initialize(files_from: nil, **)
          super(**)
          raise Unresolvable.new(:mismatch, "#{files_from.inspect} is no kept folder") unless files_from.nil? || files_from.to_s.match?(KEPT)

          @files_from = files_from
        end

        def update_dir = @data_dir.join(Job::DIRECTORY)
        def previous_root = update_dir.join("kept-#{id}")

        def live(place) = @data_dir.join(place)
        def kept(place) = previous_root.join(place)

        # Where each place's new folder waits before it is live, and where it goes back to.
        def incoming(place)
          place == "files" && @files_from ? update_dir.join(@files_from, "files") : staging_root.join(place)
        end

        # The live folder that is a link, or nil. A rename would move the link and not what it points at, so what was live could
        # not be told apart from what is, nor kept whole: such a Brain is not switched.
        def linked = PLACES.find { live(it).symlink? }

        # Everything the renames need, judged before the first one, and the kept folder with its note (`until`, when Brain
        # stopped, and `core`, the Core's versions its databases have, and `packages`, the
        # declarative ones there were). A Brain with no document yet has no files/.
        def open_kept!(note = {})
          raise Unresolvable.new(:mismatch, "#{live(linked)} is a link") if linked

          PLACES.each { |place| raise Unresolvable.new(:no_storage, "#{incoming(place)} is not there") unless folder?(incoming(place)) }
          raise Unresolvable.new(:no_storage, "#{storage} is not there") unless folder?(storage)
          raise Unresolvable.new(:occupied, "#{previous_root} is already there") if previous_root.exist?

          live("files").mkpath(mode: 0o700)
          previous_root.mkpath(mode: 0o700)
          File.open(previous_root.join(NOTE), File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
            file.write(JSON.generate(note))
            file.flush
            @durable.sync(file)
          end
          @durable.dir(previous_root)
          @durable.dir(@data_dir)
          @durable.dir(update_dir)
        end

        def exchange!(place)
          @durable.rename(live(place), kept(place))
          @durable.rename(incoming(place), live(place))
        end

        # `current` is not a restore's to move: the version that runs goes on running.
        def touched?(_previous_target = nil) = PLACES.any? { kept(it).exist? }

        def back!(_previous_target = nil)
          PLACES.reverse_each { put_back(it) }
          close_kept!
          set_aside!(failed_root)
        end

        def set_staging_aside!
          close_kept!
          set_aside!(discarded)
        end

        # Takes away the kept folder this switch opened, when nothing but its note is in it.
        def close_kept!
          return unless folder?(previous_root) && (previous_root.children(false).map(&:to_s) - [ NOTE ]).empty?

          FileUtils.rm_f(previous_root.join(NOTE))
          previous_root.rmdir
        end

        # After a way back that stands, the folder its files came from has only the databases that were copied: it is set
        # aside, by a rename, for the sweep. Asked of a job that ended well, whose own plan names that folder.
        def retire!
          return unless @files_from && forward_consistent? && folder?(spent = update_dir.join(@files_from))

          set_aside!(discarded, spent)
        end

        # Both places live and both kept: the restored databases stand with the restored files.
        def forward_consistent?(_name = nil)
          PLACES.all? { folder?(live(it)) && folder?(kept(it)) && !incoming(it).exist? }
        end

        private
          def put_back(place)
            unless kept(place).exist?
              raise Unresolvable.new(:no_storage, "#{place}: neither live nor kept") unless live(place).directory?
              return
            end

            if live(place).exist?
              raise Unresolvable.new(:occupied, "#{incoming(place)} is already there") if incoming(place).exist?
              raise Unresolvable.new(:no_storage, "#{incoming(place).dirname} is not there") unless incoming(place).dirname.directory?

              @durable.rename(live(place), incoming(place))
            end
            @durable.rename(kept(place), live(place))
          end

          def set_aside!(aside, folder = staging_root)
            return unless folder.exist?
            raise Unresolvable.new(:occupied, "#{aside} is already there") if aside.exist?

            @durable.rename(folder, aside)
          end

          # A real folder: a link would be renamed in place of what it points at.
          def folder?(path) = path.directory? && !path.symlink?
      end
    end
  end
end
