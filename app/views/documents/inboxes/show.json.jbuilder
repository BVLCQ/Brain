json.data do
  json.total @total
  json.to_archive @to_archive
  json.originals @originals do |original|
    text = Original::Text.new(original, extracted: original.text_extracted.to_i.positive?)

    json.code original.code
    json.kind original.kind
    json.captured_at original.captured_at.iso8601
    json.filename original.file.filename.to_s
    json.key original.key
    json.reference original.reference
    json.text text.source
    json.note text.note
    json.to_archive original.artifact_written.to_i.positive?
  end
end
json.summary [ t("documents.pipeline.list", count: @total - @to_archive), (t("documents.pipeline.to_archive", count: @to_archive) if @to_archive.positive?) ].compact.join(" ")
