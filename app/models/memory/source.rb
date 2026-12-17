# The record a bank result cites, read from the database (the truth; the bank is derived, spec/05 §2): the documents
# Memory::Corpus sends, an original that is not discarded, a decision or a win. It gives the result its provenance, the
# date its fact is as of (the bank's own date is when Brain sent it), its class, and what superseded it. A code no such
# record has is not a source: the router never cites it.
class Memory::Source < Data.define(:code, :prov, :on, :fact_class, :superseded_by)
  class << self
    # The sources of these codes, by code; a code that names nothing standing is left out.
    def find(codes)
      codes = codes.filter_map { Codes.parse(it) }.uniq
      by_prefix = codes.group_by { Codes.split(it).first }

      [ *originals(by_prefix["SRC"]), *decisions(by_prefix["DEC"]), *wins(by_prefix["WIN"]) ].index_by(&:code)
    end

    private
      def originals(codes)
        return [] if codes.blank?

        Original.where(code: codes).where.not(status: "descartado").includes(:artifact).map do |original|
          artifact = original.artifact
          new(code: original.code, prov: artifact&.prov.presence || "doc", on: artifact&.occurred_on || original.captured_at.in_time_zone(Current.zone).to_date,
            fact_class: nil, superseded_by: nil)
        end
      end

      def decisions(codes)
        return [] if codes.blank?

        Decision.where(code: codes).includes(:superseded_by).map do |decision|
          new(code: decision.code, prov: decision.prov.presence || "declarado", on: decision.decided_on, fact_class: "decisao",
            superseded_by: decision.superseded_by&.code)
        end
      end

      def wins(codes)
        return [] if codes.blank?

        Win.where(code: codes).map do |win|
          new(code: win.code, prov: win.prov.presence || "declarado", on: win.delivered_on, fact_class: nil, superseded_by: nil)
        end
      end
  end
end
