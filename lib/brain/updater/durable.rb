# frozen_string_literal: true

module Brain
  module Updater
    # What makes a file or a rename survive a power loss: the file is flushed, and so is the folder that names it. The
    # updater goes live only through this (spec/08 §5), and a test replaces it with a spy to prove the order.
    #
    # On macOS `fsync` only hands the data to the drive, which may keep it in its own cache; `F_FULLFSYNC` asks the drive to
    # write it out, so that is what a flush is there. A file or a file system that does not take it gets the plain `fsync`.
    class Durable
      # fcntl.h on macOS; Ruby's Fcntl has no name for it.
      F_FULLFSYNC = 51

      def initialize(darwin: RUBY_PLATFORM.include?("darwin"))
        @darwin = darwin
      end

      def file(path)
        File.open(path, "r") { sync(it) }
      end

      def dir(path)
        File.open(path, "r") { sync(it) }
      end

      # One open file or folder, to the disk.
      def sync(io)
        return true if @darwin && full_sync(io)

        io.fsync
        true
      end

      # Every file under `path`, then each folder from the deepest up, then `path` itself.
      def tree(path)
        Dir.glob("**/*", File::FNM_DOTMATCH, base: path.to_s).reject { File.basename(it).match?(/\A\.\.?\z/) }.sort.reverse.each do |entry|
          full = File.join(path.to_s, entry)
          next if File.symlink?(full)

          File.directory?(full) ? dir(full) : file(full)
        end
        dir(path)
      end

      # A rename, then both folders it touched, so neither the old name nor the new one can come back after a crash.
      def rename(from, to)
        File.rename(from, to)
        dir(File.dirname(to.to_s))
        dir(File.dirname(from.to_s)) unless File.dirname(from.to_s) == File.dirname(to.to_s)
      end

      private
        def full_sync(io)
          io.fcntl(F_FULLFSYNC)
          true
        rescue SystemCallError, NotImplementedError
          false
        end
    end
  end
end
