module Brain
  module Extensions
    # What an extension's kind of export says, and where he asks for it (spec/06 §4, K-05): a builder answers one document of
    # these parts, and the Core dates it, cleans every text (a code gives way to its record's title), and writes it in both
    # formats. A builder never says the day, the format or the place, and says when what it hands over was `kept` from an earlier day.
    #
    #   Exports.document(title: "Fornadas", sources: [ Exports.source("BATCH-0001", "Fornada da manhã") ],
    #     sections: [ Exports.section("Resumo", Exports.list([ "Fornadas: 1" ])) ])
    module Exports
      extend self

      def document(title:, sections:, sources:, intro: nil, kept: false)
        ::Export::Document.new(title:, exported_on: ::Current.today, intro:, sections:, sources:, kept:)
      end

      def section(heading, *blocks) = ::Export::Document::Section.new(heading:, blocks:)
      def paragraph(text) = ::Export::Document::Paragraph.new(text:)
      def list(items) = ::Export::Document::List.new(items:)
      # `filter` is the place of the column the page offers as a choice, or nil.
      def table(columns, rows, filter: nil) = ::Export::Document::Table.new(columns:, rows:, filter:)
      # A record the document speaks of: the only place its code is written.
      def source(code, title) = ::Export::Document::Source.new(code:, title:)

      # What the Core's `exports/panel` draws, for the page of the kind this builder makes; nil while its extension is off.
      def panel(builder) = ::Export::Panel.for(builder)
    end
  end
end
