# Where a linked document is, as someone wrote it: an original's code, a Drive document (its address or its id), a page's
# address, or plain text. The link keeps it as it was written; `canonical` is the one form Brain compares, so two
# spellings of one document are the same document everywhere (linking, unlinking, undoing, the owner's word). What Brain
# cannot know without asking the outside stays another document: a shortener, a Drive shortcut, a copy.
module DocLink::Ref
  extend self

  # Brain 2's watch.DRIVE_ID_RE and DRIVE_URL_RE, the address one only on Drive's hosts, on their own or inside another
  # address that leads there.
  DRIVE_ID = /\A[A-Za-z0-9_-]{10,}\z/
  DRIVE_HOST = %r{(?<![\w.-])(?:docs|drive|sheets|slides)\.google\.com\.?(?::\d+)?(?=/)}i
  DRIVE_PATH = %r{/(?:d|folders)/([A-Za-z0-9_-]{10,})|[?&;#]id=([A-Za-z0-9_-]{10,})}i

  # A page's address, in its parts: the host, the port, the path, the query and the fragment.
  PAGE = %r{\Ahttps?://(?:[^/?#@]*@)?([^/?#:@]+?)\.?(?::(\d+))?(/[^?#]*)?(?:\?([^#]*))?(?:#(.*))?\z}i
  ORIGINAL_PAGE = %r{\A(?:https?://[^/?#]+)?/documentos/([^/?#]+)/?(?:[?#].*)?\z}i

  # Controls no address has, and that a form's field does not carry back whole (NUL, line feeds). U+0085 is a line break
  # Unicode has, and it is kept as written.
  CONTROL = /[\u0000-\u001f\u007f-\u0084\u0086-\u009f]/

  # The document itself, whatever spelling named it.
  def canonical(ref)
    text = plain(ref)

    if (code = code_in(text))
      code
    elsif (id = drive_id(text))
      "drive:#{id}"
    else
      page(text) || text
    end
  end

  def same?(one, other)
    canonical(one) == canonical(other)
  end

  # A Drive document's id, from its address or the id itself (watch.drive_doc_id); nil when the ref is not one.
  def drive_id(ref)
    text = plain(decoded(plain(ref)))

    if (host = DRIVE_HOST.match(text))
      DRIVE_PATH.match(host.post_match)&.captures&.compact&.first
    elsif DRIVE_ID.match?(text) && code_in(text).nil?
      text
    end
  end

  # Whether a person reading it would see nothing.
  def unreadable?(text)
    plain(text).empty?
  end

  private
    # What a reader sees of it, on one line: every space and line break is one space, and what Brain::Invisible hides goes.
    def plain(text)
      text.to_s.dup.force_encoding(Encoding::UTF_8).scrub("").unicode_normalize(:nfc).gsub(/[[:space:]]+/, " ").gsub(Brain::Invisible::HIDDEN, "").squish
    end

    # A record's code in its current form: `src-901`, an old one, in full-width digits or with another dash, or the
    # address of the original's page.
    def code_in(text)
      named = ORIGINAL_PAGE.match(text)&.[](1) || text
      Codes.parse(named.unicode_normalize(:nfkc).gsub(/\p{Pd}/, "-"))
    end

    # Its percent signs read, twice over for an address carried inside another one.
    def decoded(text)
      unescape(unescape(text))
    end

    # A run of escapes read as the text it stands for; one that has an escape to `keep` stays, in capitals.
    def unescape(text, keep: nil)
      text.gsub(/(?:%\h\h)+/) do |run|
        if keep&.match?(run)
          run.upcase
        else
          [ run.delete("%") ].pack("H*").force_encoding(Encoding::UTF_8).scrub("")
        end
      end
    end

    # A page's address without what does not change the page: the scheme's and the host's case, http for https, the
    # default port, a user, a last slash, needless escapes, the order of the query, its utm_ marks, and a fragment that is
    # not a route (`#/pedidos`).
    def page(text)
      if (match = PAGE.match(text))
        host, port, path, query, fragment = match.captures
        port = nil if port.in?(%w[ 80 443 ])
        query = query.to_s.split("&").compact_blank.grep_v(/\Autm_/i).map { unescape(it, keep: /%(?:23|25|26|2B|3D)/i) }.sort.join("&")

        address = "https://#{host.downcase}"
        address += ":#{port}" if port
        address += unescape(path.to_s, keep: /%(?:23|25|2F|3F)/i).chomp("/")
        address += "?#{query}" if query.present?
        address += "##{fragment}" if fragment.to_s.start_with?("/", "!")
        address
      end
    end
end
