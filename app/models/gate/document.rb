# A text that leaves as a document, as he reads it before his yes (#402): where it goes, its lines as they will be there, and
# whatever else the payload hands over, so that nothing of it is out of sight. Revisão, the export's page and the gate's dialog
# draw this one (gates/_document). It only draws: what is approved, its digest and what an agent relays are the payload itself.
class Gate::Document < Data.define(:destination, :lines, :fields)
  # Nil for a payload that carries no document, which keeps the form it had. The text comes one line of it a line.
  def self.of(payload, destination:)
    if payload["kind"] == Doors::Attempt::DRIVE_DOC && payload["content"].is_a?(Array)
      new(destination:, lines: Gate::Line.payload(payload["content"]), fields: payload.except("content").map { |key, value| [ label(key), key == "kind" ? kind_of(value) : worded(value) ] })
    end
  end

  # One with no words yet is named by its key: never left out.
  def self.label(key) = I18n.t(key, scope: "gates.document.fields", default: key.to_s)

  def self.kind_of(value) = Gate::Line.payload([ I18n.t(value, scope: "gates.document.kinds", default: value.to_s) ]).sole

  def self.worded(value)
    case value
    when nil, true, false then Gate::Line.say("gates.document.#{value.nil? ? "none" : value}")
    else Gate::Line.payload([ value.is_a?(String) ? value : value.to_json ]).sole
    end
  end
  private_class_method :label, :kind_of, :worded
end
