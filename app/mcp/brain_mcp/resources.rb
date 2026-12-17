require "mcp"

module BrainMcp
  # The resources (spec/03 §5): `brain://contract`, generated from the catalog; the extraction templates by kind, from
  # Brain::SkillPack (the files `brain skill install` writes too); and the ICE rubric, read from its single source in the
  # `opportunities` extension and listed only while that extension is on (P4-12 moves it to the extension's own point).
  #
  # A read looks its URI up, whole, in a fixed table: nothing of the URI ever reaches a path or a query, and a URI the
  # table does not hold is refused with a message that does not repeat it.
  module Resources
    MIME = "text/markdown"
    RUBRIC = "brain://rubric/ice"
    TEMPLATE = "brain://templates/extraction/%s"

    Entry = Data.define(:uri, :name, :description, :extension, :reader)

    module_function

    def entries
      [ Entry.new(uri: Contract::URI, name: "contract", description: I18n.t("mcp.resources.contract"), extension: nil, reader: -> { Contract.markdown }),
        *Brain::SkillPack::EXTRACTION_KINDS.map do |kind|
          Entry.new(uri: format(TEMPLATE, kind), name: "extraction_#{kind}", description: I18n.t("mcp.resources.extraction.#{kind}"), extension: nil,
            reader: -> { Brain::SkillPack.extraction_templates.fetch(kind) })
        end,
        Entry.new(uri: RUBRIC, name: "rubric_ice", description: I18n.t("mcp.resources.rubric_ice"), extension: "opportunities",
          reader: -> { "Opportunities::Opportunity::Rubric".constantize.as_markdown }) ]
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
