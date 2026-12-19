module GitRepos
  # What git hands back is the repository's text, written by whoever committed: untrusted. It is decoded as UTF-8, and
  # what cannot be shown as it is (bytes that are no UTF-8, terminal escapes, controls, odd line breaks) is shown
  # escaped, so a name can neither change identity nor break the snapshot's Markdown (Brain 2's repos.py:86-110).
  module Text
    # A terminal escape (CSI, OSC or any other ESC sequence).
    ESCAPE = /\e(?:\[[0-?]*[ -\/]*[@-~]|\][^\a\e]*(?:\a|\e\\)?|[@-Z\\-_])?/
    # Controls (C0 and C1, DEL), Unicode's line and paragraph breaks, and the bidi overrides.
    UNSHOWN = /[\u0000-\u001f\u007f-\u009f  ‪-‮⁦-⁩]/
    # A credential inside an address (`https://user:token@host`), Brain 2's repos.py:42.
    USERINFO = %r{(\b[a-z][a-z0-9+.-]*://)[^/\s]+@}i

    module_function

    # Bytes as text: what is no UTF-8 shown as `\xNN`, every escape and control shown escaped (`\t`, `\e`, ` `).
    def shown(bytes)
      bytes.to_s.dup.force_encoding(Encoding::UTF_8).scrub { |byte| byte.unpack("C*").map { format("\\x%02x", it) }.join }
        .gsub(UNSHOWN) { it.dump[1..-2] }
    end

    # One line of plain text: escapes dropped, every break and control a space.
    def line(text)
      shown_text = text.to_s.dup.force_encoding(Encoding::UTF_8).scrub("?").gsub(ESCAPE, "")
      shown_text.gsub(UNSHOWN, " ").squish
    end

    # An address or a message with no credential in it.
    def secretless(text)
      text.to_s.gsub(USERINFO, '\1')
    end
  end
end
