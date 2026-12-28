module Brain
  module Extensions
    # The documents linked to a record, as an extension's page lists them (K-02, spec/02 §Portfolio): Brain 2's dossier
    # of a process or an opportunity. `DocLink` is the Core's (N-01), so this is the one way an extension reads the
    # links: frozen hashes, nothing for a code no record holds or whose extension is off (O-05), the oldest link first.
    # The kind comes already worded (`kind_label`): the enum is the Core's, and its words are too.
    module Docs
      # A link as a page shows it: what it points at (a URL, a Drive id or an original's code), its kind and the
      # owner's word for it, its title, whether a source on Fontes re-reads it now, the day it was linked, and its `label`: the title,
      # or the ref when it has none, as one clean line (an agent may have written either). `drive_id` is the id of the file on Google Drive it
      # certainly points at, however its address was written, or nil.
      Link = Data.define(:ref, :kind, :kind_label, :title, :label, :watch, :linked_on, :drive_id)

      # The links of one record, in the order they were made, by any form of its code.
      def self.of(code)
        record = ::Brain::Extensions.find_record(code)
        return [].freeze unless record

        ::DocLink.of(record["code"]).order(:linked_on, :id).map do |link|
          Link.new(ref: link.ref, kind: link.kind, kind_label: ::I18n.t(link.kind, scope: "documents.doc_kinds", default: link.kind),
            title: link.title, label: link.label, watch: link.watched_source_id.present?, linked_on: link.linked_on,
            drive_id: ::DocLink::Ref.drive_id(link.ref)).freeze
        end.freeze
      end
    end
  end
end
