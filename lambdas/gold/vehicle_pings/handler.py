from concurrent.futures import ThreadPoolExecutor
import logging
import multiprocessing
import multiprocessing.context as mp_context
import multiprocessing.pool as mp_pool
import os
import threading
from typing import Any


class _SingleThreadPool:
    """In-memory single-worker pool that avoids /dev/shm POSIX SemLock in AWS Lambda."""

    def __init__(self, processes: int | None = None, initializer=None, initargs=(), **kwargs):
        if initializer:
            initializer(*initargs)
        self._executor = ThreadPoolExecutor(max_workers=1)

    def apply(self, func, args=(), kwds=None):
        return self._executor.submit(func, *args, **(kwds or {})).result()

    def apply_async(self, func, args=(), kwds=None, callback=None, error_callback=None):
        future = self._executor.submit(func, *args, **(kwds or {}))
        if callback or error_callback:
            def _done(f):
                exc = f.exception()
                if exc and error_callback:
                    error_callback(exc)
                elif not exc and callback:
                    callback(f.result())
            future.add_done_callback(_done)
        return future

    def map(self, func, iterable, chunksize=None):
        return list(self._executor.map(func, iterable))

    def imap(self, func, iterable, chunksize=1):
        return self._executor.map(func, iterable)

    def imap_unordered(self, func, iterable, chunksize=1):
        return self._executor.map(func, iterable)

    def starmap(self, func, iterable, chunksize=None):
        return [func(*args) for args in iterable]

    def close(self):
        self._executor.shutdown(wait=False)

    def terminate(self):
        self._executor.shutdown(wait=False)

    def join(self):
        self._executor.shutdown(wait=True)

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc_val, exc_tb):
        self.join()


# Patch multiprocessing primitives BEFORE importing dbt
multiprocessing.Lock = threading.Lock
multiprocessing.RLock = threading.RLock
multiprocessing.Pool = _SingleThreadPool
mp_pool.Pool = _SingleThreadPool
mp_pool.ThreadPool = _SingleThreadPool
mp_context.BaseContext.Lock = lambda self: threading.Lock()
mp_context.BaseContext.RLock = lambda self: threading.RLock()
mp_context.BaseContext.Pool = lambda self, *a, **kw: _SingleThreadPool(*a, **kw)

from dbt.cli.main import dbtRunner  # noqa: E402

logger = logging.getLogger()
logger.setLevel(logging.INFO)


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    event = event or {}
    command = event.get("command", "build")

    args = [
        command,
        "--threads", "1",
        "--project-dir", os.environ.get("DBT_PROJECT_DIR", "/var/task/dbt_project"),
        "--profiles-dir", os.environ.get("DBT_PROFILES_DIR", "/var/task/dbt_project"),
        "--target", os.environ.get("DBT_TARGET", "prod"),
        "--target-path", "/tmp/target",
        "--log-path", "/tmp/logs",
    ]

    if event.get("select"):
        args.extend(["--select", event["select"]])
    if event.get("full_refresh"):
        args.append("--full-refresh")

    res = dbtRunner().invoke(args)
    if res.exception:
        raise res.exception
    if not res.success:
        raise RuntimeError(f"dbt {command} failed")

    return {"status": "SUCCESS", "command": command}