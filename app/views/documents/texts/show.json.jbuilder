json.data do
  json.code @original.code
  json.kind @original.kind
  json.source @text.source
  json.text @slice.text
  json.offset @slice.offset
  json.limit @slice.limit
  json.total @slice.total
  json.next_offset @slice.next_offset
  json.note @text.note
  json.read_version @original.note_version if @original.quick_note?
end
json.summary(
  if @text.source.nil?
    t("documents.pipeline.text.none", code: @original.code)
  elsif @slice.next_offset
    t("documents.pipeline.text.more", code: @original.code, from: @slice.offset, to: @slice.offset + @slice.text.length, total: @slice.total, next: @slice.next_offset)
  else
    t("documents.pipeline.text.end", code: @original.code, from: @slice.offset, to: @slice.offset + @slice.text.length, total: @slice.total)
  end
)
