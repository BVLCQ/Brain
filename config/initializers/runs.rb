# Live jobs (P3-06): whenever a Solid Queue worker starts, it enqueues again the job of every run still waiting in the
# queue (Run.requeue_waiting). A worker starts with Solid Queue, and again when the supervisor replaces one that died.
# Both leave runs no job will take: a crash between a run's commit and its job's enqueue, which goes to the queue's own
# database, and a worker that died after it claimed a run's job and before the first step began, as Solid Queue fails a
# dead worker's claimed jobs and never runs them again. A run's second job waits for its lock and finds nothing to do.
# A run a crash stopped halfway is the owner's to take up (Continuar), never restarted here.
#
# It also sweeps what a crash left behind: the lock files of finished runs that no job removed
# (Run.remove_finished_locks), the working folders of runs no process runs — a session's round token with them
# (Run.remove_finished_work_dirs) — and the run tokens of those runs (AccessToken.revoke_ended_run_tokens), and
# the files of a Brain 2 import a crash cut, which no record names (Brain2::Import.sweep).
SolidQueue.on_worker_start do
  Rails.application.reloader.wrap do
    Run.requeue_waiting
    Run.remove_finished_locks
    Run.remove_finished_work_dirs
    AccessToken.revoke_ended_run_tokens
    Brain2::Import.sweep
  end
end
