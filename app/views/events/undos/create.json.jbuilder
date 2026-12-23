json.data do
  json.undone @undone.map { { id: it.id, action: it.action, undoes_event_id: it.undoes_event_id } }
  json.not_returned @not_returned if @not_returned.any?
end
json.summary t("events.undos.create.done", what: @what)
