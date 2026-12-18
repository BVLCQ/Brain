json.data do
  json.total @total
  json.originals @originals do |original|
    text = Original::Text.new(original, extracted: original.text_characters.to_i.positive?)

    json.code original.code
    json.kind original.kind
    json.captured_at original.captured_at.iso8601
    json.filename original.file.filename.to_s
    json.key original.key
    json.reference original.reference
    json.text text.source
    json.note text.note
  end
end
json.summary t("documents.pipeline.list", count: @total)
