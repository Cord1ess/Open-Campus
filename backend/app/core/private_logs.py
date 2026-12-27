"""Keeps students out of the server's log, which whoever runs the server can read.

  - An exception is logged with its type and where it happened, never with its
    message: pydantic's, for one, quotes the data that didn't fit.
  - A request is logged without the caller's address and without anything that says
    which course, trimester or teacher it was about.
"""
from __future__ import annotations

import asyncio
import logging
import traceback
from types import TracebackType

log = logging.getLogger("open_campus")

_new_record = logging.LogRecord


def install() -> None:
    """For every logger of the process, uvicorn's and asyncio's included."""
    logging.setLogRecordFactory(_private_record)
    access = logging.getLogger("uvicorn.access")
    if _anonymous not in access.filters:
        access.addFilter(_anonymous)


def _private_record(*args, **kwargs) -> logging.LogRecord:
    record = _new_record(*args, **kwargs)
    if record.exc_info:
        kind, _, trace = record.exc_info
        record.exc_info = None
        if kind is not None:
            record.exc_text = _describe(kind, trace)
    return record


def _describe(kind: type[BaseException], trace: TracebackType | None) -> str:
    places = [f"  {frame.filename}:{frame.lineno} in {frame.name}"
              for frame in traceback.extract_tb(trace)]
    return "\n".join([*places, f"{kind.__name__} (message left out: it may hold data)"])


def _anonymous(record: logging.LogRecord) -> bool:
    if isinstance(record.args, tuple) and len(record.args) == 5:
        _, method, target, version, status = record.args
        path = str(target).partition("?")[0]
        record.args = ("-", method, "/".join(path.split("/")[:3]), version, status)
    return True


def background_failure(
    loop: asyncio.AbstractEventLoop, context: dict[str, object]
) -> None:
    """The event loop's exception handler. The default one prints the failed task,
    and with it the exception's message."""
    exc = context.get("exception")
    log.error("%s", context.get("message", "background failure"),
              exc_info=exc if isinstance(exc, BaseException) else None)
