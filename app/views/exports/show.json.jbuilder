trouble = @drive.trouble
json.data do
  json.code @export.code
  json.kind @export.kind
  json.subject @export.subject_code
  json.status @export.status
  json.exported_on @export.exported_on.iso8601
  json.drive do
    json.asked @drive.asked?
    json.there @drive.there?
    json.waiting @drive.waiting?
    json.document @drive.doc.link
    # What he has to see before his yes: each line of the payload, where it goes and the warnings. `digest` is of the first two,
    # and goes back with his words.
    json.payload @drive.text
    json.destination(@drive.destination) unless trouble
    json.warnings @drive.warnings.map { it.to_s(whole_in: "warnings") } if @drive.asked?
    json.digest(trouble ? nil : @drive.digest)
    json.trouble trouble
    json.last_run @run && { id: @run.id, status: @run.state, message: @drive.last_words }
  end
end
json.summary t("exports.show.summary", code: @export.code, where: t(@drive.standing, scope: "exports.show.standing"))
