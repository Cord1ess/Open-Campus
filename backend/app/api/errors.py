"""Maps UCAM failures to the status codes the app acts on, for every route:

  409: the UCAM session is dead -> the app shows its "tap to re-login" prompt
  502: the portal is unreachable or misbehaving -> the app shows its saved copy

and keeps validation errors from echoing what was sent.
"""
from __future__ import annotations

import logging

from fastapi import FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from app.ucam.session import UcamError, UcamSessionExpired, UcamUnknownOption

log = logging.getLogger("open_campus.api")


async def _session_expired(request: Request, exc: UcamSessionExpired) -> JSONResponse:
    return JSONResponse(
        {"detail": "UCAM session expired. Please re-login."},
        status_code=status.HTTP_409_CONFLICT,
    )


async def _portal_error(request: Request, exc: UcamError) -> JSONResponse:
    # The cause goes to the server log only, with the route's own path: the real one
    # may name a teacher.
    log.warning("%s: UCAM error: %s", request.scope["route"].path, exc)
    return JSONResponse(
        {"detail": "Couldn't reach the university portal. Please try again."},
        status_code=status.HTTP_502_BAD_GATEWAY,
    )


async def _unknown_option(request: Request, exc: UcamUnknownOption) -> JSONResponse:
    return JSONResponse({"detail": str(exc)}, status_code=status.HTTP_404_NOT_FOUND)


async def _invalid_request(request: Request, exc: RequestValidationError) -> JSONResponse:
    # FastAPI's default also returns `input` and `ctx`: the submitted password.
    errors = [{k: e[k] for k in ("type", "loc", "msg")} for e in exc.errors()]
    return JSONResponse({"detail": errors}, status_code=422)


def register(app: FastAPI) -> None:
    app.add_exception_handler(UcamSessionExpired, _session_expired)
    app.add_exception_handler(UcamUnknownOption, _unknown_option)
    app.add_exception_handler(UcamError, _portal_error)
    app.add_exception_handler(RequestValidationError, _invalid_request)
