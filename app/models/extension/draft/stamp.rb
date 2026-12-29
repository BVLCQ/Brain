# What a draft's files are, told by the disk alone: every name with its kind, inode, size and times (a changed mode is a changed time), so the page can ask often whether they
# changed. No link is followed, and a folder somebody filled is looked at up to a bound.
module Extension::Draft::Stamp
  class << self
    def of(folder)
      Digest::SHA256.hexdigest(JSON.generate(entries(folder).map { |path, stat| [ path.b.unpack1("H*"), stat.ftype, stat.ino, stat.size, stat.mtime.to_r.to_s, stat.ctime.to_r.to_s ] }))
    end

    def changed_at(folder) = entries(folder).map { |_, stat| stat.mtime }.max || Time.at(0)

    private
      def entries(folder, inside = "", deep = Extension::Draft::DEEP)
        folder.each_child(false).lazy.first(Extension::Draft::LOOKED).sort.flat_map do |name|
          stat = folder.join(name).lstat
          [ [ "#{inside}#{name}", stat ], *(entries(folder.join(name), "#{inside}#{name}/", deep - 1) if stat.directory? && deep.positive?) ]
        rescue Errno::ENOENT
          []
        end.first(Extension::Draft::LOOKED)
      rescue SystemCallError
        []
      end
  end
end
