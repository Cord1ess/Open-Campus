"""Auth routes: login / logout / me.

Login takes the student's UCAM credentials, performs the UCAM login server-side,
stores the live session, and returns OUR JWT. The password is never stored.
"""
from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException, Response, status
from pydantic import BaseModel, Field

from app.auth import session_store
from app.auth.deps import BearerToken, CurrentSession
from app.auth.rate_limit import login_limiter, rate_limited
from app.ucam.login import login as ucam_login
from app.ucam.session import UcamLoginError

router = APIRouter(prefix="/auth", tags=["auth"])

_login_rate = rate_limited(
    login_limiter,
    detail="Too many login attempts. Please wait a few minutes and try again.",
)


class LoginRequest(BaseModel):
    # Bounded to limit abuse; never logged.
    student_id: str = Field(min_length=1, max_length=64)
    password: str = Field(min_length=1, max_length=256)


class LoginResponse(BaseModel):
    token: str
    roll: str


class MeResponse(BaseModel):
    roll: str


@router.post("/login", response_model=LoginResponse, dependencies=[Depends(_login_rate)])
async def login(body: LoginRequest) -> LoginResponse:
    try:
        session = await ucam_login(body.student_id, body.password)
    except UcamLoginError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid student ID or password.",
        )
    token = await session_store.create_session(session)
    return LoginResponse(token=token, roll=session.roll)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
async def logout(token: BearerToken) -> Response:
    await session_store.destroy(token)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/me", response_model=MeResponse)
async def me(session: CurrentSession) -> MeResponse:
    return MeResponse(roll=session.roll)
