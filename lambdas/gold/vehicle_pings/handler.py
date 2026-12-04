import logging
import multiprocessing.context as mp_context_module
import os
import threading
from typing import Any

from dbt.cli.main import dbtRunner

# Prevent POSIX SemLock [Errno 13] inside Lambda's sandboxed multiprocessing context
mp_context_module.BaseContext.Lock = lambda self: threading.Lock()
mp_context_module.BaseContext.RLock = lambda self: threading.RLock()

logger = logging.getLogger()
logger.setLevel(logging.INFO)


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    event = event or {}
    command = event.get("command", "run")

    args = [
        command,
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