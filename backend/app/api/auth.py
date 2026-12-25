"""Auth routes: login / logout / me.

Login takes the student's UCAM credentials, performs the UCAM login server-side,
stores the live session, and returns OUR JWT. The password is never stored.
"""
from __future__ import annotations

from fastapi import APIRouter, HTTPException, Request, Response, status
from pydantic import BaseModel, Field

from app.auth import session_store
from app.auth.deps import BearerToken, CurrentSession
from app.auth.login_guard import clean_student_id, login_attempt
from app.auth.rate_limit import client_ip
from app.ucam.login import login as ucam_login
from app.ucam.session import UcamLoginError

router = APIRouter(prefix="/auth", tags=["auth"])


class LoginRequest(BaseModel):
    # Bounded to limit abuse; never logged.
    student_id: str = Field(min_length=1, max_length=64)
    password: str = Field(min_length=1, max_length=256)


class LoginResponse(BaseModel):
    token: str
    roll: str


class MeResponse(BaseModel):
    roll: str


@router.post("/login", response_model=LoginResponse)
async def login(body: LoginRequest, request: Request) -> LoginResponse:
    invalid = HTTPException(
        status.HTTP_401_UNAUTHORIZED, detail="Invalid student ID or password.")
    student_id = clean_student_id(body.student_id)
    if student_id is None:
        raise invalid
    try:
        async with login_attempt(student_id, client_ip(request)):
            session = await ucam_login(student_id, body.password)
    except UcamLoginError:
        raise invalid
    token = await session_store.create_session(session)
    return LoginResponse(token=token, roll=session.roll)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
async def logout(token: BearerToken) -> Response:
    await session_store.destroy(token)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/me", response_model=MeResponse)
async def me(session: CurrentSession) -> MeResponse:
    return MeResponse(roll=session.roll)
