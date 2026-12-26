json.data do
  json.code @export.code
  json.kind @export.kind
  json.subject @export.subject_code
  json.status @export.status
  json.folder @export.folder.to_s
  json.files @export.digests.to_h { |extension, digest| [ extension, { name: @export.file_name(extension), sha256: digest } ] }
  json.drive @export.drive.asked? ? "espera" : "nao"
  json.replaced(@export.replaced.any? ? @export.previous.code : nil)
end
json.summary t("exports.create.#{@export.replaced.any? ? "replaced" : "done"}", code: @export.code, kind: Export::Kind.find(@export.kind).title, previous: @export.previous&.code)
