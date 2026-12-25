"""Maps UCAM failures to the status codes the app acts on, for every route:

  409: the UCAM session is dead -> the app shows its "tap to re-login" prompt
  502: the portal is unreachable or misbehaving -> the app shows its saved copy
"""
from __future__ import annotations

import logging

from fastapi import FastAPI, Request, status
from fastapi.responses import JSONResponse

from app.ucam.session import UcamError, UcamSessionExpired

log = logging.getLogger("open_campus.api")


async def _session_expired(request: Request, exc: UcamSessionExpired) -> JSONResponse:
    return JSONResponse(
        {"detail": "UCAM session expired. Please re-login."},
        status_code=status.HTTP_409_CONFLICT,
    )


async def _portal_error(request: Request, exc: UcamError) -> JSONResponse:
    # The cause goes to the server log only.
    log.warning("%s: UCAM error: %s", request.url.path, exc)
    return JSONResponse(
        {"detail": "Couldn't reach the university portal. Please try again."},
        status_code=status.HTTP_502_BAD_GATEWAY,
    )


def register(app: FastAPI) -> None:
    app.add_exception_handler(UcamSessionExpired, _session_expired)
    app.add_exception_handler(UcamError, _portal_error)
