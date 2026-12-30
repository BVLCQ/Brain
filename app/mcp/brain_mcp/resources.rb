require "mcp"

module BrainMcp
  # The resources (spec/03 §5): `brain://contract`, generated from the catalog; the guide of who writes an extension (P7-04) and the extraction templates by kind, from
  # Brain::SkillPack (the files `brain skill install` writes too); and those the loaded extensions registered at their
  # own point (P4-12, spec/11 §3), each listed and served only while its extension is on (O-05). An extension's reader
  # is a class of its own, called through its registration — never a Core table of its records.
  #
  # A read looks its URI up, whole, in the table of the moment: nothing of the URI ever reaches a path or a query, and a
  # URI the table does not hold is refused with a message that does not repeat it.
  module Resources
    MIME = "text/markdown"
    TEMPLATE = "brain://templates/extraction/%s"
    GUIDE = "brain://guides/extensions"

    # The Core's own addresses, held once: the table builds from them, and the loader refuses an extension's resource
    # at any of them (P4-12, R13).
    CORE_URIS = [ Contract::URI, GUIDE, *Brain::SkillPack::EXTRACTION_KINDS.map { format(TEMPLATE, it) } ].freeze

    Entry = Data.define(:uri, :name, :description, :extension, :reader)

    module_function

    # The Core's own resources, then every loaded extension's: the table the read looks up, whole. The contract an agent
    # meets (Endpoint.snapshot) is this table, so it names an extension's resource even while the extension is off.
    def entries
      [ Entry.new(uri: Contract::URI, name: "contract", description: I18n.t("mcp.resources.contract"), extension: nil, reader: -> { Contract.markdown }),
        Entry.new(uri: GUIDE, name: "extensions_guide", description: I18n.t("mcp.resources.extensions_guide"), extension: nil,
          reader: -> { Brain::SkillPack.extensions_guide(Brain::Launcher::Instance::COMMAND) }),
        *Brain::SkillPack::EXTRACTION_KINDS.map do |kind|
          Entry.new(uri: format(TEMPLATE, kind), name: "extraction_#{kind}", description: I18n.t("mcp.resources.extraction.#{kind}"), extension: nil,
            reader: -> { Brain::SkillPack.extraction_templates.fetch(kind) })
        end,
        *Brain::Extensions.registry.entries(:resource).map do |entry|
          attributes = entry.attributes
          Entry.new(uri: attributes[:uri], name: entry.key, description: I18n.t(attributes[:description]), extension: entry.extension,
            reader: -> { Brain::Extensions.asking(entry.extension) { attributes[:read].constantize.call } })
        end ]
    end

    # The resources served now: an extension's only while it is on.
    def available
      entries.select { it.extension.nil? || Brain::Extensions.on?(it.extension) }
    end

    def list
      available.map do |entry|
        MCP::Resource.new(uri: entry.uri, name: entry.name, description: entry.description, mime_type: MIME)
      end
    end

    def read(params)
      uri = params.is_a?(Hash) ? params[:uri] : nil
      entry = available.find { it.uri == uri } if uri.is_a?(String)
      raise MCP::Server::RequestHandlerError.new(I18n.t("mcp.resources.not_found"), nil, error_type: :invalid_params,
        error_code: JsonRpcHandler::ErrorCode::INVALID_PARAMS) unless entry

      [ { uri: entry.uri, mimeType: MIME, text: entry.reader.call } ]
    end
  end
end
