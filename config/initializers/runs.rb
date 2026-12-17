# Live jobs (P3-06): when Solid Queue starts, it enqueues again the job of every run still waiting in the queue, since a
# crash between a run's commit and its job's enqueue, which goes to the queue's own database, leaves a run no job will
# take (Run.requeue_waiting). A run a crash stopped halfway is the owner's to take up (Continuar), never restarted here.
SolidQueue.on_start { Rails.application.reloader.wrap { Run.requeue_waiting } }
