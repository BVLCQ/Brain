json.data do
  json.code @export.code
  json.kind @export.kind
  json.subject @export.subject_code
  json.status @export.status
  json.folder @export.folder.to_s
  json.files @export.digests.to_h { |extension, digest| [ extension, { name: @export.file_name(extension), sha256: digest } ] }
  json.drive({ "waiting" => "espera", "held" => "impedido" }.fetch(@export.drive.standing, "nao"))
  json.replaced(@export.replaced.any? ? @export.previous.code : nil)
end
said = t("exports.create.#{@export.replaced.any? ? "replaced" : "done"}", code: @export.code, kind: @export.kind_title, previous: @export.previous&.code)
json.summary "#{said} #{@export.drive.told("exports.create.drive")}".strip
