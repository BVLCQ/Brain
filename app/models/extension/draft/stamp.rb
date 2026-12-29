# What a draft's files are, told by the disk alone: every name with its kind, inode, size and times (a changed mode is a changed time), so the page
# can ask often whether they changed. No link is followed. One number bounds the whole walk, the nearest entries first, and a walk that did not see
# all there is says so (`more`): what is past it can change and leave the stamp as it was.
module Extension::Draft::Stamp
  Look = Data.define(:stamp, :changed_at, :more)

  class << self
    def look(folder, most = Extension::Draft::LOOKED)
      seen, more = walk(folder, most)
      told = seen.map { |path, stat| [ path.b.unpack1("H*"), stat.ftype, stat.ino, stat.size, stat.mtime.to_r.to_s, stat.ctime.to_r.to_s ] }
      Look.new(stamp: Digest::SHA256.hexdigest(JSON.generate([ told, more ])), changed_at: seen.map { |_, stat| stat.mtime }.max || Time.at(0), more:)
    end

    private
      def walk(folder, most)
        seen, more, waiting = [], false, [ nil ]
        until waiting.empty? || (more && seen.size >= most)
          entered, past = enter(folder, waiting.shift, most - seen.size)
          more ||= past
          seen.concat(entered)
          waiting.concat(entered.filter_map { |path, stat| path if stat.directory? })
        end
        [ seen, more ]
      end

      # What is in one folder of it, up to `left` entries, and whether there is more, which a folder that will not open may have too.
      def enter(folder, inside, left)
        names = Dir.each_child(File.join(folder, *inside)).first(left + 1)
        entered = names.sort.first(left).filter_map do |name|
          path = [ *inside, name ].join("/")
          [ path, lstat(File.join(folder, path)) ]
        rescue Errno::ENOENT
          nil
        end
        [ entered, names.size > left ]
      rescue Errno::ENOENT
        [ [], false ]
      rescue SystemCallError
        [ [], true ]
      end

      def lstat(path) = File.lstat(path)
  end
end
