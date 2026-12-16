# Solid Cable writes broadcasts from a background thread, in small batches. A process that exits right after a write
# (a rake task, a script, `bin/rails runner`) would drop what is still queued, and the owner's open pages would miss
# that change (E-13), so the queue is flushed on the way out. A process that never broadcast has nothing to flush.
at_exit { ActionCable.server.pubsub.shutdown }
