# Where a linked document is, as someone wrote it: an original's code, a Drive document (its address or its id), a page's
# address, or plain text. The link keeps it as it was written. Whether two of them are one document is two questions, with
# opposite safe sides, so a caller picks one on purpose:
#
# - `certainly_same?` is strict: in doubt they are two documents, and both stay on the page.
# - `possibly_same?` is broad: in doubt they are one, and an agent alone asks the owner.
#
# The broad form is worked out from the strict one (`identity`), so what is certainly the same is always possibly the same.
module DocLink::Ref
  extend self

  # Brain 2's watch.DRIVE_ID_RE, and Drive's own hosts.
  DRIVE_ID = /\A[A-Za-z0-9_-]{10,}\z/
  DRIVE_HOST = /(?:docs|drive|sheets|slides|drive\.usercontent)\.google\.com/i
  # Where Drive's addresses carry the id: in the path, or in the query of the ones that open or download a file.
  DRIVE_PATH = %r{/(?:d|folders)/([A-Za-z0-9_-]{10,})(?=/|\z)}
  DRIVE_OPENERS = %r{/(?:open|uc|download|thumbnail|viewer|folderview|leaf)\z}
  # The same, read broadly: anywhere in the text, in any case, in any parameter.
  DRIVE_ANYWHERE = %r{(?<![\w.-])(?:#{DRIVE_HOST}|lh\d\.googleusercontent\.com)\.?(?::\d+)?(?=/).*?(?:/(?:d|folders)/+|[?&;#](?:src)?id=)([A-Za-z0-9_-]{10,})}i

  # The addresses that only lead to another one, whole in a parameter: where, and in which.
  REDIRECTORS = {
    "www.google.com" => [ "/url", %w[ q url ] ], "google.com" => [ "/url", %w[ q url ] ], "accounts.google.com" => [ nil, %w[ continue ] ]
  }.freeze

  # Pages whose one address holds many documents, told apart by an id inside it (a message, a note), wherever it is filed.
  # `at` is every host and path under which one of them is reached, since the same item opens in all of them; `ids`, the
  # forms its id takes. An id is compared only with one of its own form: a message has several, and Brain cannot turn one
  # into another.
  MAILBOXES = {
    "chat" => { at: %r{(?:chat\.google\.com|mail\.google\.com/(?:chat|mail/[^#]*#chat))(?![\w.-])},
      ids: { space: %r{/(?:space|room|dm|chat)/([\w-]{8,})} } },
    "gmail" => { at: %r{(?:mail\.google|(?:(?:www|mail)\.)?(?:gmail|googlemail))\.com(?![\w.-])},
      ids: { token: %r{#[^?]*/([A-Za-z]{20,})/?(?=\?|\z)}, hex: %r{(?:#[^?]*/|[?&](?:th|message_id)=)(\h{14,18})(?!\w)},
        thread: /thread-[af](?::|%3A)([\w-]{6,})/i } },
    "keep" => { at: %r{(?:keep\.google\.com|drive\.google\.com/keep)(?![\w.-])},
      ids: { server: %r{#\w+/([A-Za-z0-9_-]{20,})/?\z}, client: %r{#\w+/(\h+\.\h+)/?\z} } },
    "outlook" => { at: %r{(?:(?:www\.)?outlook\.com|outlook\.(?:office|office365|live)\.com|outlook\.cloud\.microsoft|outlook\.office365\.us)(?![\w.-])},
      ids: { message: %r{(?:/id/|/read/|/item/|[?&#](?:item)?id=)(A[AQ]Mk[\w%+=-]{16,})}i,
        conversation: %r{(?:/id/|/read/|/item/|[?&#](?:item)?id=)(A[AQ]Qk[\w%+=-]{16,})}i } }
  }.freeze

  # A page's address, in its parts; and one written without its scheme.
  PAGE = %r{\A(?:(?<scheme>https?)://)(?:(?<user>[^/?#@]*)@)?(?<host>[^/?#:@\s]+)(?::(?<port>\d+))?(?<path>/[^?#]*)?(?:\?(?<query>[^#]*))?(?:\#(?<fragment>.*))?\z}i
  SCHEMELESS = %r{\A(?://)?(?=[^/?#\s]+\.[^/?#\s.]+/)}
  DEFAULT_PORTS = { "http" => "80", "https" => "443" }.freeze
  LOOPBACK = /\A(?:localhost|127\.0\.0\.1)\z/i
  # What a campaign adds to an address, which changes no page.
  TRACKING = /\A(?:utm_\w+|gclid|gbraid|wbraid|dclid|fbclid|msclkid|yclid|igshid|mc_[ce]id)(?:=|\z)/i

  # An original's code, alone or in its page's address; and read broadly, on any host and in the ways a person writes one.
  ORIGINAL_PAGE = %r{\A/documentos/([^/?#]+)/?\z}
  ORIGINAL_ANYWHERE = %r{(?:\A|(?:\A|/)documentos/+)SRC[\s_-]*(\d+)(?=\z|[/?#])}i

  # Controls no address has, and that a form's field does not carry back whole (NUL, line feeds). U+0085 is a line break
  # Unicode has, and it is kept as written.
  CONTROL = /[\u0000-\u001f\u007f-\u0084\u0086-\u009f]/

  # What a ref may be, for the broad question: the page, and the document inside it when the page holds many.
  Likeness = Data.define(:page, :form, :item) do
    def may_be?(other)
      page == other.page && (item == other.item || form != other.form)
    end
  end

  # Whether they are the same document for certain, so a new link takes the other's place. When unsure: no, they are two.
  def certainly_same?(one, other)
    identity(one) == identity(other)
  end

  # Whether they may be the same document, so what the owner said of one holds for the other. When unsure: yes.
  def possibly_same?(one, other)
    likeness(one).may_be?(likeness(other))
  end

  # The document a ref certainly is: what kind of ref, and its value without what surely changes nothing.
  def identity(ref)
    text = destination(visible(ref))

    if (code = original_in(text))
      [ :original, code ]
    elsif (id = drive_id_in(text))
      [ :drive, id ]
    elsif (address = address_of(text))
      [ :page, address ]
    else
      [ :text, text ]
    end
  end

  # A Drive document's id, from its address or the id itself (watch.drive_doc_id); nil when the ref is not one for certain.
  def drive_id(ref)
    kind, value = identity(ref)
    value if kind == :drive
  end

  # Whether a person reading it would see nothing.
  def unreadable?(text)
    visible(text).empty?
  end

  private
    # What a reader sees of it, on one line: every space and line break is one space, and what Brain::Invisible hides goes.
    def visible(text)
      text.to_s.dup.force_encoding(Encoding::UTF_8).scrub("").gsub(/[[:space:]]+/, " ").gsub(Brain::Invisible::HIDDEN, "").squish
    end

    # -- the strict form ------------------------------------------------------------------------------------------------

    # The address a known redirector leads to, or the text itself.
    def destination(text)
      if (page = PAGE.match(text)) && (path, names = REDIRECTORS[page[:host].downcase]) && (path.nil? || page[:path] == path)
        inside = names.filter_map { |name| parameter(page, name) }.first
      end

      inside&.match?(PAGE) ? destination(inside) : text
    end

    # An original's code in its current form (`src-901`, in full-width digits, with another dash), or its page's address,
    # relative or on this machine. Another host's `/documentos/` is another site's.
    def original_in(text)
      page = PAGE.match(text)
      path = page ? (page[:path] if LOOPBACK.match?(page[:host])) : text[/\A[^?#]*/]
      code = code_in(ORIGINAL_PAGE.match(path.to_s)&.[](1) || text)
      code if code&.start_with?("SRC-")
    end

    def code_in(text)
      Codes.parse(text.unicode_normalize(:nfkc).gsub(/\p{Pd}/, "-"))
    end

    def drive_id_in(text)
      text = "https://#{text}" if text.match?(%r{\A#{DRIVE_HOST}/}i)

      if (page = PAGE.match(text))
        if page[:host].match?(/\A#{DRIVE_HOST}\z/i)
          path = plain_escapes(page[:path].to_s)
          path[DRIVE_PATH, 1] || (%w[ id srcid ].filter_map { parameter(page, it) }.first&.then { it[DRIVE_ID] } if path.match?(DRIVE_OPENERS))
        end
      elsif DRIVE_ID.match?(text) && code_in(text).nil?
        text
      end
    end

    # A page's address with nothing changed but what the standard says changes nothing (RFC 3986 §6.2): the case of the
    # scheme and the host, the scheme's own port, the empty path, and escapes of what needs none.
    def address_of(text)
      if (page = PAGE.match(text))
        scheme = page[:scheme].downcase
        address = "#{scheme}://"
        address += "#{page[:user]}@" if page[:user]
        address += page[:host].downcase
        address += ":#{page[:port]}" if page[:port] && page[:port] != DEFAULT_PORTS[scheme]
        address += plain_escapes(page[:path] || "/")
        address += "?#{plain_escapes(page[:query])}" if page[:query]
        address += "##{plain_escapes(page[:fragment])}" if page[:fragment].present?
        address
      end
    end

    # A parameter of the page's query, its escapes read; nil when they are not UTF-8.
    def parameter(page, name)
      value = page[:query].to_s.split("&").find { it.start_with?("#{name}=") }&.delete_prefix("#{name}=")
      read = value && bytes_of(value.tr("+", " "))
      visible(read) if read&.valid_encoding?
    end

    def bytes_of(text)
      text.b.gsub(/%\h\h/n) { it.delete("%").hex.chr }.force_encoding(Encoding::UTF_8)
    end

    # The text with its escapes read where they stand for a letter, a digit or `-._~`, which never need one. Every other
    # escape stays, in capitals: a `%2F` is no slash, and a `%E7` that is not UTF-8 is a letter of some other alphabet.
    def plain_escapes(text)
      text.gsub(/(?:%\h\h)+/) do |run|
        bytes_of(run).each_char.map { it.valid_encoding? && it.match?(/[[:alnum:]\-._~]/) ? it : it.bytes.map { |byte| "%%%02X" % byte }.join }.join
      end
    end

    # -- the broad form -------------------------------------------------------------------------------------------------

    def likeness(ref)
      kind, value = identity(ref)
      text = readable(value)

      if (number = text[ORIGINAL_ANYWHERE, 1])
        whole "original:#{number.to_i}"
      elsif (code = code_in(text))
        whole code
      elsif (id = kind == :drive ? value : text[DRIVE_ANYWHERE, 1] || text[DRIVE_ID])
        whole "drive:#{id.downcase}"
      elsif (page = PAGE.match(value) || (PAGE.match(value.sub(SCHEMELESS, "https://")) if value.match?(SCHEMELESS)))
        in_mailbox(value) || whole(page_of(page))
      else
        whole text.downcase
      end
    end

    def whole(page)
      Likeness.new(page:, form: nil, item: nil)
    end

    # The document of a page that holds many: this one, or one whose address it carries with the id (a link a mail filter
    # rewrote). The page's own id not read, it may be any of them.
    def in_mailbox(value)
      [ value, value.gsub(/(?:%\h\h)+/) { |run| bytes_of(run).then { it.valid_encoding? ? it : run } } ].each do |text|
        text.split(%r{https?://}i).compact_blank.each_with_index do |address, depth|
          host, rest = address.match(%r{\A([^/?#]*)(.*)\z}m).captures
          place = readable(host).downcase.split("@").last.to_s.sub(/\.?(?::\d+)?\z/, "") + rest
          site, found = MAILBOXES.find { |_, mailbox| place.match?(/\A#{mailbox[:at]}/) }
          form, id = found[:ids].lazy.filter_map { |name, pattern| [ name, place[pattern, 1] ] if place.match?(pattern) }.first if site
          return Likeness.new(page: site, form:, item: id && readable(id).tr("-_", "+/").sub(/=+\z/, "")) if id || (site && depth.zero?)
        end
      end
      nil
    end

    # A page's address without what seldom tells two pages apart: the scheme, a user, `www.`, the web's ports, doubled and
    # last slashes, escapes, the order of the query, a campaign's marks, and the fragment.
    def page_of(page)
      host = readable(page[:host]).downcase.delete_prefix("www.").chomp(".")
      host += ":#{page[:port]}" if page[:port] && !page[:port].in?(DEFAULT_PORTS.values)
      query = page[:query].to_s.split(/&(?:amp;)?/).compact_blank.grep_v(TRACKING).map { readable(it.tr("+", " ")) }.sort.join("&")

      [ host + readable(page[:path].to_s).squeeze("/").chomp("/"), query.presence ].compact.join("?")
    end

    # The text with its escapes read, twice over for an address carried inside another one, in one form of each letter.
    def readable(text)
      2.times { text = text.gsub(/(?:%\h\h)+/) { |run| bytes_of(run).then { it.valid_encoding? ? it : run } } }
      visible(text.unicode_normalize(:nfkc).gsub(/\p{Pd}/, "-"))
    end
end
