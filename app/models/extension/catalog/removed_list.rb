# `removed.yaml`: the extensions the catalog took out, each by its name, with why in one line of PT-BR.
#
#   format: 1
#   removed:
#     - name: diario_do_forno
#       reason: mandava os pedidos para um endereço que não declarava
#
# It is taken whole or not at all: a list with an item that names no extension was not written by the catalog's rules, and one in
# another format is for another Brain. What it says beside the name never keeps an extension on: a reason that cannot be shown is
# left out, and a field this Brain does not know is passed over.
module Extension::Catalog::RemovedList
  FORMAT = 1
  REASON_MAX = 200
  # What StrictYaml may count: room for more than 5,000 names.
  MAX_NODES = 60_000

  # { name => reason or nil }
  def self.parse(text)
    document = Brain::Extensions::Declarative::StrictYaml.load(text, file: "removed.yaml", max_nodes: MAX_NODES)
    raise Extension::Catalog::Unreadable, "not a list of format #{FORMAT}" unless document.is_a?(Hash) && document["format"] == FORMAT && document["removed"].is_a?(Array)

    document["removed"].to_h do |item|
      name, reason = item.values_at("name", "reason") if item.is_a?(Hash)
      raise Extension::Catalog::Unreadable, "an item with no name" unless name.is_a?(String) && Brain::Extensions::Manifest::NAME.match?(name)

      [ name, (reason if Brain::Extensions::Declarative.line?(reason, REASON_MAX)) ]
    end
  rescue Brain::Extensions::Refused => refused
    raise Extension::Catalog::Unreadable, refused.reason.to_s
  end
end
