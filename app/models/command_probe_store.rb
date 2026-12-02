# Phase 0 in-memory probe store for proving ADR-0002 (HTML, JSON, CLI and MCP
# dispatching to the same Rails controller action before Phase 1 tables exist).
class CommandProbeStore
  DEFAULT_ITEMS = [
    { code: "PROBE-0001", title: "Conferir o forno", note: "Revisar temperatura antes da primeira fornada", via: "seed" },
    { code: "PROBE-0002", title: "Revisar entrega de farinha", note: "Confirmar recebimento com heitor-demo", via: "seed" }
  ].freeze

  @mutex = Mutex.new
  @items = DEFAULT_ITEMS.map(&:dup)
  @sequence = @items.size

  class << self
    def list
      @mutex.synchronize { @items.map(&:dup) }
    end

    def create(title:, note: nil, via: "html")
      cleaned_title = title.to_s.strip
      return [ false, nil, I18n.t("command_probes.errors.blank_title") ] if cleaned_title.empty?

      item = @mutex.synchronize do
        @sequence += 1
        entry = {
          code: format("PROBE-%04d", @sequence),
          title: cleaned_title,
          note: note.to_s.strip.presence,
          via: via.to_s
        }.compact
        @items << entry
        entry.dup
      end

      [ true, item, nil ]
    end

    def reset!
      @mutex.synchronize do
        @items = DEFAULT_ITEMS.map(&:dup)
        @sequence = @items.size
      end
    end
  end
end
