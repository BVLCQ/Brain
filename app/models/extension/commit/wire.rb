# Git's protocol, version 2, over `https`: the one question Brain asks a repository (a commit, alone, with no file larger than a package
# may have), and the pack inside the answer. https://git-scm.com/docs/protocol-v2
module Extension::Commit::Wire
  class Unreadable < StandardError; end
  # The repository says, in git's own words, that it does not give the commit: GitHub answers so, with a 200, for one it does not have.
  class Missing < StandardError; end

  # Not compressed again: what is counted as it arrives is what there is. The request says nothing but what it asks for.
  HEADERS = { "Git-Protocol" => "version=2", "Content-Type" => "application/x-git-upload-pack-request", "Accept" => "application/x-git-upload-pack-result",
    "Accept-Encoding" => "identity", "User-Agent" => "Brain" }.freeze
  LARGEST = "300k"

  FLUSH, BETWEEN = "0000", "0001"
  # The parts of the answer that carry the pack, and one that says it failed.
  DATA, FAILED = 1, 3

  class << self
    # Which commit the repository is at, by the one name that says it.
    def asking_head = [ line("command=ls-refs"), BETWEEN, line("ref-prefix HEAD"), FLUSH ].join

    def head(answer)
      each_line_of(answer) do |text|
        sha, name = text.chomp.split(" ")
        return sha if name == "HEAD" && sha.match?(/\A\h{40}\z/)
      end
      raise Missing, "the repository is at no commit"
    end

    def asking(sha)
      [ line("command=fetch"), BETWEEN, *[ "no-progress", "ofs-delta", "want #{sha}", "deepen 1", "filter blob:limit=#{LARGEST}", "done" ].map { line(it) }, FLUSH ].join
    end

    # The bytes of the pack, put together from the lines that carry them.
    def pack(answer)
      inside, bytes = false, +"".b
      each_line_of(answer) do |text|
        if !inside && text.start_with?("ERR ") then raise Missing, "the repository does not give this commit"
        elsif !inside then inside = text.chomp == "packfile"
        elsif text.getbyte(0) == DATA then bytes << text.byteslice(1..)
        elsif text.getbyte(0) == FAILED then raise Unreadable, "the repository gave up"
        end
      end
      inside ? bytes : raise(Unreadable, "no pack in the answer")
    end

    private
      def line(text) = format("%04x%s\n", text.bytesize + 5, text)

      def each_line_of(answer)
        at = 0
        while at < answer.bytesize
          length = answer.byteslice(at, 4)[/\A\h{4}\z/]&.hex or raise Unreadable, "not a line of git's"
          at += 4
          next if length <= 4

          text = answer.byteslice(at, length - 4).to_s
          raise Unreadable, "a line cut short" if text.bytesize < length - 4

          yield text
          at += length - 4
        end
      end
  end
end
