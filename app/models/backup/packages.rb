# The packages of the declarative extensions (N-03, ADR-0030) as a copy takes them (issue #372): the owner's texts, which lie
# beside the databases and nowhere else. Each is read as a start of Brain reads it (Declarative::Files): once, by its layout, with
# no link followed, and what was read is what is written. One whose files hold and whose rules do not (a typing mistake, a newer
# Brain's key) is his all the same, and goes in: what may run is judged where it is put back (Backup::Restore::Packages).
module Backup::Packages
  Declarative = Brain::Extensions::Declarative

  # Each folder's name with its texts by path, or, for one that is left out, a name that can be said and nil.
  def self.each
    folders.each do |dir|
      texts = read(dir)
      yield texts ? dir.basename.to_s : said(dir), texts unless texts == {}
    end
  end

  class << self
    private
      # A folder of packages that is a link, or somebody else's, is read by nobody: it is named whole.
      def folders
        Declarative.root ? Declarative.folders(Declarative.root) : []
      rescue Brain::Extensions::Refused
        [ Declarative.root ]
      end

      def read(dir)
        Declarative::Files.read(dir) if dir != Declarative.root && Declarative.name?(dir.basename.to_s)
      rescue Brain::Extensions::Refused
        nil
      end

      def said(dir) = Declarative.quote(dir.basename).presence || "?"
  end
end
