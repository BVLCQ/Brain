# What leaves this computer because of memory, and to where, in words (#407, P-10): the one place a page, a notice or a mode's
# card takes them from, so none says "nada sai" on its own. What leaves is MemorySetup#egress, per part and by its provider;
# `mode` is the one in use or another, told with the providers he has. With the memory extension off (`provided` false)
# Brain sends nothing now, whatever is chosen, and the words say so. The server that is here may still be the one of an earlier
# choice (Memory::ServerSetup): until it is created again, `server` says what it does, and nothing says that nothing leaves.
class MemorySetup::Leaving
  attr_reader :parts, :provided

  def initialize(setup, mode:, provided:)
    @setup, @mode, @provided = setup, mode, provided
    @parts = setup.egress(mode:)
  end

  def any? = parts.any?

  # The only one that lets a page say so.
  def nothing? = parts.empty? && server.nil?

  # What the server here still does, or that Brain does not know it; nil when it is as he chose. Another mode is applied by creating
  # it again, except `none`, which leaves it running.
  def server
    return @server if defined?(@server)

    @server = (Memory::ServerSetup.new(@setup, on: @provided && @mode != "none" && !@setup.elsewhere?).to_s if @mode.in?([ @setup.mode, "none" ]))
  end

  # Who gets it, each named once.
  def names(parts = self.parts)
    parts.map(&:name).uniq.to_sentence
  end

  # What the memory server sends by itself, in no register of Brain's (P-18); the decider, and a server that is not Brain's, are asked by Brain.
  def by_server
    parts.reject { it.slot.in?([ "decider", MemorySetup::SERVER ]) }
  end

  # One sentence, for a notice.
  def to_s
    [ choice, server ].compact.join(" ")
  end

  # What he chose, alone.
  def choice
    if parts.empty? then t("nothing") unless server
    elsif provided then t("names", names:)
    elsif server then t("would", names:)
    else t("off", names:)
    end
  end

  # The mode in a card's words: what it means, what goes and to where.
  def description
    if server.nil? then own_words
    elsif any? then "#{own_words}. #{server}"
    else server
    end
  end

  # What the other parts send, for the form that chooses the provider of this one; nil when none leaves.
  def but(slot)
    listed(parts.reject { it.slot == slot }).presence
  end

  private
    def own_words
      case @mode
      when "none" then t("modes.none")
      when "embed" then embed
      else full
      end
    end

    def embed
      if any? then t("modes.embed.out", parts: listed)
      elsif MemorySetup.unsupported("embeddings", @setup.provider_of("embeddings")) then t("modes.embed.unchosen")
      else vectors_here
      end
    end

    def full
      if @setup.vendor("llm").nil?
        any? ? t("modes.full.unchosen_and", parts: listed) : t("modes.full.unchosen")
      else
        any? ? t("modes.full.out", parts: listed) : t("modes.full.here")
      end
    end

    def listed(parts = self.parts)
      parts.map { t("part", where: it.where, what: it.what) }.join("; ")
    end

    def vectors_here
      @setup.vendor("embeddings").custom? ? t("modes.embed.own") : t("modes.embed.here")
    end

    def t(key, **values)
      I18n.t(key, scope: "memory_setup.leaving", **values)
    end
end
