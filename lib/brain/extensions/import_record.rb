module Brain
  module Extensions
    # A Brain 2 ledger record as an import entry receives it (spec/09 §2): the envelope's fields in Brain 2's order
    # (R01-05), frozen through and through, so the entry cannot change what it was handed. Unknown top-level keys are
    # dropped; `data` is always there, and keeps every key it had.
    ImportRecord = Data.define(:seq, :ts, :type, :id, :date, :actor, :by, :prov, :source, :data) do
      def self.from(envelope)
        fields = JSON.parse(envelope.to_h.to_json, freeze: true)
        new(**members.index_with { fields[it.to_s] }, data: fields["data"] || {}.freeze)
      end
    end
  end
end
