# frozen_string_literal: true

require "base64"
require "digest"
require "fileutils"
require "openssl"
require "pathname"
require "rubygems/package"
require "securerandom"
require "zlib"
require_relative "passages"

module Brain
  module Updater
    # A release's package, checked before anything of it is unpacked, and unpacked beside the current version (spec/08
    # §5): its SHA-256 against the release's `SHA256SUMS`, that list's signature when a key is configured, the tarball's
    # entries (one top-level folder, nothing outside it, no link that leaves it), and the folder it makes (a Brain of the
    # version the release names, with the Ruby the running Brain has). A package that fails any of it is refused, and
    # nothing of it stays on the machine.
    class Package
      # `reason` is a key of `update.reasons` in the locale, the plain words the page shows; `detail` is for the log.
      class Refused < StandardError
        attr_reader :reason

        def initialize(reason, detail = reason.to_s)
          @reason = reason.to_sym
          super(detail)
        end
      end

      SHA256_LINE = /\A(?<sum>[0-9a-fA-F]{64})  (?<name>[^\/\n]+)\z/
      MAX_ENTRIES = 200_000
      MAX_UNPACKED = 4 * 1024**3

      class << self
        # `SHA256SUMS`, as `shasum -a 256 -c` reads it, as { file name => lowercase hex }.
        def sums(text)
          text.each_line(chomp: true).filter_map { SHA256_LINE.match(it) }.to_h { [ it[:name], it[:sum].downcase ] }
        end

        def sha256(path)
          Digest::SHA256.file(path.to_s).hexdigest
        end

        def checksum!(path, name, sums)
          expected = sums[name] or raise Refused.new(:checksum, "#{name} is not in SHA256SUMS")
          raise Refused.new(:checksum, "#{name} does not match SHA256SUMS") unless sha256(path) == expected
        end

        # `signature` is Ed25519's 64 bytes, raw or as base64; `key` is the public key's PEM.
        def signature!(data, signature, key)
          raise Refused.new(:signature, "SHA256SUMS has no signature") if signature.to_s.empty?

          bytes = signature.bytesize == 64 ? signature : Base64.strict_decode64(signature.strip)
          raise Refused.new(:signature, "SHA256SUMS' signature does not verify") unless OpenSSL::PKey.read(key).verify(nil, bytes, data)
        rescue ArgumentError, OpenSSL::PKey::PKeyError
          raise Refused.new(:signature, "SHA256SUMS' signature is unreadable")
        end

        # Unpacks `tarball` into `versions/<name>`, through a folder of its own that is renamed into place, so a package
        # that fails half-way leaves no version behind. A folder of that name already there is kept (renamed aside, never
        # written over). `vouched_by` is what the release must hold for the next one to be judged by. Answers the release's folder.
        def unpack(tarball, versions:, name:, version:, sha256:, ruby: RUBY_VERSION, vouched_by: nil)
          versions = Pathname(versions)
          versions.mkpath
          staging = versions.join(".unpack.#{SecureRandom.hex(4)}")
          staging.mkdir(0o700)
          extract(tarball, staging, name)
          check_release!(staging.join(name), version:, ruby:)
          raise Refused.new(:package, "the release does not hold the key and the papers that vouched for it") unless keeps_trust?(staging.join(name), vouched_by)
          staging.join(name, ".brain-sha256").write("#{sha256}\n")
          settle(staging.join(name), versions.join(name))
        ensure
          FileUtils.rm_rf(staging) if staging
        end

        # Whether the release's own files hold the key that signed it and the papers that led there, `{ key:, papers: }`. Once it
        # runs they are all Brain remembers of its keys, so one that held another key would take back a key that was left, or strand
        # him. Nil asks nothing: no key vouched, or one that no release ships.
        def keeps_trust?(release, vouched_by)
          return true if vouched_by.nil?

          Passages.id(release.join(Passages::KEY_FILE).binread) == Passages.id(vouched_by[:key]) &&
            Passages.read(release.join(Passages::FILE)) == vouched_by[:papers].b
        rescue SystemCallError, Passages::Invalid
          false
        end

        # The release's Ruby pin, from its mise.toml; nil when it has none.
        def ruby_pin(release)
          release.join("mise.toml").read[/^ruby\s*=\s*"([^"]+)"/, 1]
        rescue SystemCallError
          nil
        end

        def version_of(release)
          release.join("lib/brain/constants.rb").read[/VERSION = "([^"]+)"/, 1]
        rescue SystemCallError
          nil
        end

        private
          def extract(tarball, staging, name)
            entries = unpacked = 0
            root = staging.realpath

            Zlib::GzipReader.open(tarball.to_s) do |gz|
              Gem::Package::TarReader.new(gz).each do |entry|
                entries += 1
                unpacked += entry.header.size.to_i
                raise Refused.new(:package, "too large a package") if entries > MAX_ENTRIES || unpacked > MAX_UNPACKED

                relative = entry_path(entry.full_name, name)
                next if relative.nil?

                target = root.join(relative)
                if entry.directory?
                  make_directories(target, root)
                elsif entry.file?
                  write_file(entry, target, root)
                elsif entry.symlink?
                  write_link(entry, target, root)
                else
                  raise Refused.new(:package, "#{entry.full_name} is neither a file, a folder nor a link")
                end
              end
            end
          rescue Zlib::Error, Gem::Package::Error, EOFError
            raise Refused.new(:package, "the package is not a gzip tarball")
          end

          # The entry's path inside the staging folder, or nil for the top folder itself; a name outside the release's
          # own folder, absolute or climbing out refuses the package.
          def entry_path(full_name, name)
            path = full_name.delete_prefix("./").chomp("/")
            parts = path.split("/")
            return nil if parts == [ name ]

            if path.start_with?("/") || parts.first != name || parts.any? { it == ".." || it.empty? || it.include?("\0") }
              raise Refused.new(:package, "#{full_name} is outside #{name}/")
            end
            path
          end

          # Creates `directory` and what is missing above it one folder at a time, each part judged after the links in it are
          # followed: a link an earlier entry made never takes a later folder or file out of the release. Answers its real path.
          def make_directories(directory, root)
            current = root
            directory.relative_path_from(root).each_filename do |part|
              current = current.join(part)
              Dir.mkdir(current, 0o755) unless current.symlink? || current.exist?
              inside!(current.realpath, root, current)
            end
            current.realpath
          rescue Errno::ENOENT, Errno::ELOOP, Errno::ENOTDIR
            raise Refused.new(:package, "#{directory.basename} goes through a link that does not lead into the release")
          end

          def write_file(entry, target, root)
            inside!(make_directories(target.dirname, root), root, target)
            mode = entry.header.mode.to_i & 0o755 | 0o600
            File.open(target, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, mode) do |file|
              while (chunk = entry.read(1 << 20))
                file.write(chunk)
              end
            end
            File.chmod(mode, target)
          end

          # A link only to a path inside the release, written relative; one that points out would let a later entry write
          # through it.
          def write_link(entry, target, root)
            link = entry.header.linkname.to_s
            raise Refused.new(:package, "#{entry.full_name} links outside the release") if link.empty? || link.start_with?("/")

            real_directory = make_directories(target.dirname, root)
            inside!(real_directory, root, target)
            destination = real_directory.join(link).cleanpath
            raise Refused.new(:package, "#{entry.full_name} links outside the release") unless destination.to_s.start_with?("#{root}/")

            File.symlink(link, target)
          end

          def inside!(directory, root, target)
            raise Refused.new(:package, "#{target.basename} would land outside the release") unless directory == root || directory.to_s.start_with?("#{root}/")
          end

          def check_release!(release, version:, ruby:)
            raise Refused.new(:package, "the package has no bin/rails") unless release.join("bin/rails").file?
            raise Refused.new(:package, "the package is Brain #{version_of(release).inspect}, not #{version}") unless version_of(release) == version

            pin = ruby_pin(release)
            raise Refused.new(:ruby, "the release pins Ruby #{pin.inspect}, this Brain runs #{ruby}") unless pin == ruby
          end

          def settle(release, place)
            File.rename(place, versions_aside(place)) if place.exist? || place.symlink?
            File.rename(release, place)
            place
          end

          def versions_aside(place)
            place.dirname.join(".replaced.#{place.basename}.#{Time.now.utc.strftime("%Y%m%dT%H%M%SZ")}.#{SecureRandom.hex(2)}")
          end
      end
    end
  end
end
