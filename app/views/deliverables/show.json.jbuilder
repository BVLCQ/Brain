json.data do
  json.deliverable { json.partial! "deliverables/deliverable", deliverable: }
end
json.summary summary
