import logging
import os
import shutil
from pathlib import Path
from typing import Any

# Ensure HOME and XDG config paths point to writable /tmp before dbt initializes
os.environ.setdefault("HOME", "/tmp")
os.environ.setdefault("XDG_CONFIG_HOME", "/tmp")

from dbt.cli.main import dbtRunner, dbtRunnerResult

logger = logging.getLogger()
logger.setLevel(logging.INFO)

DBT_PROJECT_DIR = os.environ.get("DBT_PROJECT_DIR", "/var/task/dbt_project")
DBT_PROFILES_DIR = os.environ.get("DBT_PROFILES_DIR", "/var/task/dbt_project")
DBT_TARGET = os.environ.get("DBT_TARGET", "prod")
DBT_TARGET_PATH = "/tmp/target"
DBT_LOG_PATH = "/tmp/logs"


def _prepare_tmp_dirs() -> None:
    """Ensure clean writable /tmp directories on warm Lambda container reuse."""
    os.chdir("/tmp")
    for path_str in (DBT_TARGET_PATH, DBT_LOG_PATH):
        path = Path(path_str)
        if path.exists():
            shutil.rmtree(path)
        path.mkdir(parents=True, exist_ok=True)


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    """
    Execute dbt commands inside AWS Lambda against Athena/Iceberg.

    Supported optional event keys:
      - command (str): dbt subcommand ('build', 'run', 'test'). Defaults to 'build'
      - select (str): Optional dbt node selection (e.g., 'dim_routes dim_stops')
      - full_refresh (bool): Whether to pass --full-refresh. Defaults to False.
    """
    event = event or {}
    command = event.get("command", "build")
    select = event.get("select")
    full_refresh = bool(event.get("full_refresh", False))

    if command not in {"build", "run", "test"}:
        raise ValueError(f"Unsupported dbt command: {command}")

    _prepare_tmp_dirs()

    cli_args = [
        "--single-threaded",
        command,
        "--project-dir", DBT_PROJECT_DIR,
        "--profiles-dir", DBT_PROFILES_DIR,
        "--target", DBT_TARGET,
        "--target-path", DBT_TARGET_PATH,
        "--log-path", DBT_LOG_PATH,
    ]

    if select:
        cli_args.extend(["--select", select])

    if full_refresh and command in {"build", "run"}:
        cli_args.append("--full-refresh")

    logger.info("Executing dbt CLI args: %s", cli_args)

    dbt = dbtRunner()
    res: dbtRunnerResult = dbt.invoke(cli_args)

    if res.exception is not None:
        logger.error("dbt raised an unhandled exception: %s", res.exception)
        raise RuntimeError(f"dbt execution crashed: {res.exception}") from res.exception

    if not res.success:
        logger.error("dbt command '%s' completed with model or test failures.", command)
        raise RuntimeError(f"dbt '{command}' failed. Check CloudWatch logs for details.")

    # Summarize executed node statuses for Step Functions output & CloudWatch visibility
    node_results = []
    if res.result:
        for r in res.result:
            node_results.append({
                "node": r.node.name,
                "status": str(r.status),
                "execution_time_sec": round(r.execution_time, 2) if r.execution_time is not None else None,
            })

    summary = {
        "status": "SUCCESS",
        "command": command,
        "select": select or "ALL",
        "full_refresh": full_refresh,
        "nodes_executed": len(node_results),
        "results": node_results,
    }
    logger.info("dbt build succeeded: %s", summary)
    return summary